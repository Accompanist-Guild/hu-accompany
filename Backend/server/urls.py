#from django.urls import path, include

#urlpatterns = [
#    path("", include("api.urls")),
#]
from django.urls import path, include
from django.conf import settings
from django.urls import re_path
from server import legal, views

urlpatterns = [
    path("", include("features.practice_hub.feedback_api.urls")),
    path("", include("features.score_library.urls")),
    path("", include("features.practice_hub.guidelines.urls")),
    path("", include("features.hum_to_song.urls")),
    path("", include("features.accounts.urls")),
    re_path(r'^storage/(?P<path>.*)$', views.storage),
    *[re_path(rf'^{name}/?$', legal.page_view(name)) for name in legal.TITLES],
]