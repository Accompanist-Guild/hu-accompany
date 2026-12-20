from django.apps import AppConfig


class GuidelinesConfig(AppConfig):
    default_auto_field = "django.db.models.BigAutoField"
    name = "features.practice_hub.guidelines"
    # The label the migrations were applied under (and the table prefix: guidelines_guideline),
    # kept so moving the folder from guidelines/ doesn't orphan them.
    label = "guidelines"
