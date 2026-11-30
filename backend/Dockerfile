FROM python:3.11-slim

WORKDIR /app

# Сначала ставим зависимости (для кэширования слоев)
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

# Копируем весь код проекта
COPY . .

# Запускаем FastAPI (поменяй app.main:app на свой путь до объекта FastAPI)
CMD ["uvicorn", "app.main:app", "--host", "0.0.0.0", "--port", "8000"]