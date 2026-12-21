# Звіт про виконання лабораторної роботи: Встановлення та налаштування Jenkins і реалізація базового CI/CD пайплайну

## 1. Мета та архітектура рішення

Метою роботи є розгортання та налаштування CI/CD-інфраструктури на базі **Jenkins** за моделлю **Controller (Диспетчер) — Agent — Deployment Server** та реалізація автоматизованого пайплайну для вебзастосунку **LifeDays** (Python 3.12, Flask, Gunicorn, Nginx).

Для відтворюваності середовища інфраструктуру реалізовано у вигляді Docker Compose-стеку з виділеною мережею `192.168.56.0/24`:

| Компонент | Контейнер / Вузол | IP-адреса | Призначення |
| :--- | :--- | :--- | :--- |
| **Jenkins Controller (Диспетчер)** | `jenkins-controller` | `192.168.56.101` (порт `8080`) | Керування пайплайнами, планування збірок, зберігання секретів і артефактів (`0` локальних виконавців). |
| **Jenkins Agent** | `jenkins-agent` (`agent-linux-python`) | `192.168.56.102` | Виконання етапів пайплайну під міткою `linux-python` (Python 3.12, `venv`, `pytest`, `openssh-client`, `curl`). |
| **Deployment Server** | `deploy-server` | `192.168.56.104` (порт `80` → `8081` на хості) | Продакшн-сервер з **Nginx** (reverse proxy) та **Gunicorn**, куди розгортається застосунок через SSH. |

---

## 2. Крок 1. Підготовка інфраструктури та Docker Compose

Конфігурацію інфраструктури винесено у файли:
- `docker-compose.yml` — опис трьох сервісів, тому `jenkins_home` та мережі `lifedays-net` (`192.168.56.0/24`);
- `docker/jenkins-controller/Dockerfile` та `plugins.txt` — образ `jenkins/jenkins:lts-jdk17` із попередньо встановленими плагінами (`workflow-aggregator`, `git`, `ssh-agent`, `ssh-slaves`, `junit`, `configuration-as-code`, `pipeline-stage-view`, `job-dsl`);
- `docker/jenkins-agent/Dockerfile` — образ на базі `ubuntu:24.04` з OpenJDK 17, Python 3.12, `python3-venv`, `git`, `curl` та `openssh-server`;
- `docker/deploy-server/Dockerfile` — образ на базі `ubuntu:24.04` з Nginx (`config/nginx.conf`), Python 3.12, користувачем `deploy`, директоріями `/opt/lifedays/{incoming,releases}` та `systemctl-shim.sh` для керування процесом Gunicorn у контейнері.

### Генерація SSH-ключів та запуск контейнерів

Для безпечної взаємодії без паролів було згенеровано дві пари Ed25519-ключів (`agent_id_ed25519` для підключення диспетчера до агента та `deploy_id_ed25519` для деплою з агента на `192.168.56.104`):

```bash
ssh-keygen -t ed25519 -N '' -f docker/.keys/agent_id_ed25519
ssh-keygen -t ed25519 -N '' -f docker/.keys/deploy_id_ed25519
docker compose up -d --build
```

Приватні ключі додано до `.gitignore` (`docker/.keys/`) і не потрапляють до репозиторію.

---

## 3. Крок 2. Налаштування Jenkins Controller, Agent та Credentials

Налаштування Jenkins автоматизовано через **Jenkins Configuration as Code (JCasC)** у файлі `docker/jenkins-controller/casc.yaml`:
- вимкнено майстер початкового налаштування та створено обліковий запис адміністратора (`admin`);
- на контролері встановлено `numExecutors: 0`, щоб усі збірки обов'язково делегувалися на агент;
- додано постійний SSH-вузол `agent-linux-python` (`192.168.56.102:22`) із міткою `linux-python`;
- зареєстровано глобальні SSH-облікові дані `agent-ssh` (користувач `jenkins`) та `deploy-ssh` (користувач `deploy`);
- за допомогою Job DSL створено пайплайн-завдання `lifedays-ci-cd`, яке зчитує `Jenkinsfile` із Git-репозиторію.

### Головна панель Jenkins

![Jenkins Dashboard](docs/screenshots/01-jenkins-dashboard.png)

### Вузли Jenkins (Controller + Agent `agent-linux-python`)

Агент `agent-linux-python` успішно підключився по SSH і перебуває в стані Online:

![Jenkins Nodes](docs/screenshots/02-jenkins-nodes.png)

### Налаштовані облікові дані (Credentials)

У системному сховищі Jenkins налаштовано SSH-ключі `agent-ssh` та `deploy-ssh`:

![Jenkins Credentials](docs/screenshots/03-jenkins-credentials.png)

---

## 4. Крок 3. Реалізація базового CI/CD пайплайну (`Jenkinsfile`)

Пайплайн описано декларативно у файлі [`Jenkinsfile`](Jenkinsfile) і він виконується на агенті з міткою `linux-python`:

1. **Checkout** — очищення робочої директорії (`deleteDir()`) та отримання вихідного коду з гілки `main`.
2. **Dependencies** — створення ізольованого віртуального середовища `.venv` та встановлення залежностей з `requirements-dev.txt`.
3. **Tests** — запуск юніт- та інтеграційних тестів (`pytest -q --junitxml=results.xml`) із подальшим збереженням JUnit-звіту в `post { always { junit 'results.xml' } }`.
4. **Package** — формування архіву релізу `dist/lifedays.tar.gz` (`app.py`, `calculator.py`, `VERSION`, `requirements.txt`, `templates`, `static`) та його архівація в Jenkins (`archiveArtifacts`).
5. **Deploy** — передача архіву по `scp` на `deploy@192.168.56.104:/opt/lifedays/incoming/$BUILD_NUMBER.tar.gz` через `sshagent(credentials: ['deploy-ssh'])` та виконання скрипту [`scripts/deploy.sh`](scripts/deploy.sh). Скрипт створює реліз у `/opt/lifedays/releases/$BUILD_NUMBER`, розгортає `.venv`, атомарно перемикає симлінк `/opt/lifedays/current`, перезапускає `lifedays.service` (Gunicorn) та перевіряє `/health` (з автоматичним відкатом до попереднього релізу в разі збою).
6. **Smoke test** — фінальна перевірка доступності `http://192.168.56.104/health` та наявності заголовка `LifeDays` на головній сторінці.

---

## 5. Крок 4. Результати виконання пайплайну та перевірка деплою

### Stage View та артефакти збірки

Збірка `#4` успішно пройшла всі 6 етапів за ~12 секунд, артефакт `lifedays.tar.gz` збережено на контролері:

![Pipeline Stage View](docs/screenshots/04-pipeline-stage-view.png)

### Консольний вивід збірки (Deploy & Smoke test)

У лозі збірки зафіксовано передачу архіву, встановлення залежностей на сервері деплою, перевірку `/health` (`{"status":"ok","version":"1.0.0"}`) та статус `Finished: SUCCESS`:

![Pipeline Console Output](docs/screenshots/05-pipeline-console.png)

### Звіт тестування (JUnit)

Усі **11 тестів** (`tests/test_app.py` та `tests/test_calculator.py`) пройшли без помилок:

![JUnit Test Results](docs/screenshots/06-test-results.png)

### Перевірка роботи розгорнутого вебзастосунку

Вебзастосунок доступний через Nginx на `http://localhost:8081/` (порт `80` контейнера `deploy-server` / `192.168.56.104`) та коректно виконує розрахунок днів:

![Deployed LifeDays App](docs/screenshots/07-lifedays-app.png)

---

## 6. Локальний запуск інфраструктури

```bash
# 1. Згенерувати SSH-ключі (одноразово)
mkdir -p docker/.keys
ssh-keygen -t ed25519 -N '' -f docker/.keys/agent_id_ed25519
ssh-keygen -t ed25519 -N '' -f docker/.keys/deploy_id_ed25519

# 2. Запустити Jenkins Controller, Agent та Deployment Server
docker compose up -d --build
```

Після запуску:
- **Jenkins UI**: `http://localhost:8080` (логін: `admin`, пароль: `admin123`)
- **Розгорнутий LifeDays**: `http://localhost:8081`

---

## 7. Висновки

У ході роботи було розгорнуто трикомпонентну CI/CD-інфраструктуру Jenkins (Controller, SSH-агент `linux-python` та Deployment Server з Nginx + Gunicorn), автоматизовано конфігурацію через JCasC та реалізовано повний цикл доставки коду від коміту в Git до розгортання та smoke-тестування вебзастосунку LifeDays.
