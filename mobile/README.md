# Путешествуем вместе

Мобильное приложение использует API из ветки `origin/backend`. Для
запуска нужны PostgreSQL и FastAPI из этой ветки. Бэкенд читает
`DATABASE_URL` и `JWT_SECRET`, его точка входа — `app.main:app` из
каталога `backend`. Укажите адрес API с префиксом `/api/v1`.

```sh
flutter pub get
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8000/api/v1
```

Этот адрес подходит эмулятору Android. Для симулятора iOS используйте
`http://localhost:8000/api/v1`. Для релизной сборки укажите HTTPS-адрес
развёрнутого API.

План поездки показывает расходы по `plan_event_id` и позволяет привязать
существующий расход. Создание расходов относится к отдельной фиче.

Приглашение можно открыть в приложении или вставить ссылку либо код в форму
«Вступить по коду». Для открытия HTTPS-ссылок из других приложений домен
`t-travel.app` должен публиковать `.well-known/assetlinks.json` для подписи
Android и `.well-known/apple-app-site-association` для команды и bundle ID iOS.
