# Гайд по работе с Backend API — «Совместные поездки» (Т-Банк)

## 1. Подключение для Flutter-разработчиков

### Базовый URL (`BASE_URL`)
Бэкенд раздаётся через **Cloudflare Tunnel**. Перед началом работы бэкендер выдаёт актуальную ссылку вида:
```text
https://xxxx-xxxx-xxxx.trycloudflare.com
```

Вынесите её в единый конфиг на клиенте (так как при перезапуске туннеля ссылка меняется):
- **REST API:** `<BASE_URL>/api/v1/...`
- **Swagger UI (документация и тесты):** `<BASE_URL>/docs`
- **WebSocket уведомлений:** замените `https://` на `wss://`:
  ```text
  wss://xxxx-xxxx-xxxx.trycloudflare.com/api/v1/ws/notifications?token=<JWT_TOKEN>
  ```

---

### Авторизация (JWT)
1. Вызовите `POST /api/v1/auth/login` с `phone` (нормализуется на сервере в `+7XXXXXXXXXX`) и `name`.
   - Если пользователя ещё нет в БД — он создастся автоматически (`is_new_user: true`).
2. Сохраните `access_token` локально на устройстве.
3. Во все защищённые запросы передавайте заголовок:
   ```text
   Authorization: Bearer <access_token>
   ```
4. При выходе из аккаунта просто удалите токен на клиенте.

---

### Важные правила и контракты API

1. **Деньги — только в целых копейках (`int`):**
   - Пример: `150000` в JSON = `1500.00 ₽` в UI (на клиенте делим на `100`).
   - Все суммы расходов и переводов строго `> 0`, доли и плановая стоимость `>= 0`.

2. **Идемпотентность для оффлайна (`client_temp_id`):**
   - Клиент генерирует UUID v4 перед отправкой для `POST /expenses`, `POST /disputes`, `POST /plan-events`, `POST /transfers`.
   - При повторной отправке того же запроса с тем же `client_temp_id` дубликат не создаётся — сервер вернёт уже сохранённую запись.

3. **Загрузка чеков и фото (`POST /api/v1/files/upload`):**
   - Сначала загрузите файл как `multipart/form-data` (поле `file`).
   - Сервер вернёт `url` (`/static/uploads/...`), который затем передаётся в `receipt_url` расхода или `evidence_url` спора.

4. **Бизнес-ограничения (чтобы не ловить `400` / `403` / `409`):**
   - **План поездки:** дата события (`scheduled_at`) должна попадать в период поездки `[start_date, end_date]`. Расход (`expense_date`) может быть и вне периода поездки.
   - **Доли расхода:** сумма всех `shares[i].amount` должна строго равняться `amount` расхода.
   - **Редактирование/удаление расхода:** только плательщик (`paid_by_user_id`) или организатор (`ORGANIZER`).
   - **Споры:** открыть спор (`OPEN`) может любой участник; закрыть (`RESOLVED` / `CANCELLED`) — **только `ORGANIZER`**. Наличие открытого спора выставляет `is_disputed = true`, но не исключает расход из расчёта баланса.
   - **Удаление участника:** нельзя удалить из поездки человека, у которого уже есть расходы, доли или переводы (`409 Conflict`).
   - **Переводы (`SettlementTransfer`):**
     - Перевод можно создать **только** по паре `from_user -> to_user`, которая есть в `suggested_transfers` (из `GET /balances`), и на сумму `<=` текущего долга по этой паре.
     - Нельзя создать повторный неподтверждённый перевод (`MARKED_PAID`) по тому же основанию (`comment`) (`409 Conflict`); по другому основанию — можно.
     - Баланс `B(u)` уменьшается только после подтверждения получателем (`POST .../confirm` → `CONFIRMED`).
   - **Завершение поездки (`POST /trips/{tripId}/complete`):** доступно только `ORGANIZER` и только когда `is_settled == true` (все балансы `0`, нет `OPEN` споров и нет `MARKED_PAID` переводов). После перехода в `COMPLETED` любые изменения в поездке заблокированы.

5. **WebSocket-уведомления:**
   - При открытии сокета сервер в реальном времени шлёт события формата:
     ```json
     {
       "event": "notification.created",
       "unread_count": 2,
       "payload": { "...": "NotificationDto" }
     }
     ```
   - При старте приложения или возврате из оффлайна сначала вызовите `GET /api/v1/notifications`, чтобы подтянуть пропущенные уведомления.

---

### Карта эндпоинтов (`/api/v1`)

| Группа | Метод и путь | Назначение |
|---|---|---|
| **Auth / Users** | `POST /auth/login` | Вход / регистрация по телефону |
| | `GET /users/me`, `PATCH /users/me` | Профиль текущего пользователя |
| **Files** | `POST /files/upload` | Загрузка фото чека/доказательства |
| **Trips** | `GET /trips/`, `POST /trips/` | Список поездок / создание поездки |
| | `POST /trips/join/{inviteCode}` | Вступление по invite-коду |
| | `GET /trips/{tripId}`, `PATCH /trips/{tripId}` | Детали / редактирование поездки |
| | `POST /trips/{tripId}/complete` | Завершение поездки (`ORGANIZER`) |
| | `DELETE /trips/{tripId}/members/{userId}` | Удаление участника (`ORGANIZER`) |
| **Plan** | `GET /trips/{tripId}/plan-events/` | Список событий плана |
| | `POST /trips/{tripId}/plan-events/` | Создать событие (с `client_temp_id`) |
| | `PATCH /DELETE .../plan-events/{eventId}` | Обновить / удалить событие |
| **Expenses** | `GET /trips/{tripId}/expenses/` | Список расходов (с `is_disputed`) |
| | `POST /trips/{tripId}/expenses/` | Создать расход + доли |
| | `GET /PATCH /DELETE .../expenses/{expenseId}` | Детали / правка / удаление расхода |
| | `POST .../expenses/{expenseId}/disputes` | Открыть спор |
| | `PATCH .../disputes/{disputeId}` | Закрыть спор (`ORGANIZER`) |
| **Balances** | `GET /trips/{tripId}/balances` | Балансы + минимальные переводы |
| | `GET /POST /trips/{tripId}/transfers` | История / отметка перевода (`MARKED_PAID`) |
| | `POST .../transfers/{id}/confirm` | Подтвердить получение (`CONFIRMED`) |
| | `POST .../transfers/{id}/reject` | Отклонить отметку (`REJECTED`) |
| | `POST /trips/{tripId}/transfers/remind` | Напомнить должнику |
| **Notifications** | `GET /notifications` | История уведомлений + `unread_count` |
| | `POST /notifications/{id}/read`, `read-all` | Отметить прочитанным |
| | `WS /ws/notifications?token=<jwt>` | Push-уведомления в реальном времени |

---

## 2. Локальный запуск и хостинг для бэкендера

### Вариант А: Запуск через Docker (рекомендуется)
1. Откройте **Docker Desktop** на Windows.
2. Из корня репозитория (`t-bank-travel-together/`) запустите:
   ```bash
   docker compose up -d --build
   ```
   - Контейнер PostgreSQL поднимется на порту `5433` и автоматически накатит `backend/db/init.sql`.
   - Контейнер FastAPI поднимется на порту `8000` (`http://localhost:8000/docs`).
3. Полезные команды:
   - Логи бэкенда: `docker compose logs -f backend`
   - Остановить контейнеры: `docker compose down`
   - Полный сброс БД и перенакатка `init.sql`: `docker compose down -v && docker compose up -d --build`

### Вариант Б: Локальный запуск без Docker (на локальной PostgreSQL)
1. Убедитесь, что в `backend/.env` указаны `DATABASE_URL` и `JWT_SECRET` (от 32 символов).
2. Из папки `backend/` запустите:
   ```bash
   python -m uvicorn app.main:app --reload
   ```

### Раздача наружу через Cloudflare Tunnel
Когда сервер работает на `http://localhost:8000`, в отдельном окне терминала запустите:
```bash
cloudflared tunnel --url http://localhost:8000
```
Скопируйте выданную ссылку `https://....trycloudflare.com` из консоли и отправьте фронтендерам как новый `BASE_URL`. Пока открыт этот терминал и работает сервер, API и WebSocket доступны с любых устройств и эмуляторов.
