from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    DATABASE_URL: str

    # в Settings:
    JWT_SECRET: str
    JWT_EXPIRE_MINUTES: int = 60 * 24 * 7
    model_config = SettingsConfigDict(env_file=".env", env_file_encoding="utf-8")


settings = Settings()