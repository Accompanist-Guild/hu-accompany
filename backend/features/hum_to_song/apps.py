from django.apps import AppConfig


class HumConfig(AppConfig):
    default_auto_field = "django.db.models.BigAutoField"
    name = "features.hum_to_song"
    # The label it had as hum/, kept so nothing keyed by app label changes.
    label = "hum"
