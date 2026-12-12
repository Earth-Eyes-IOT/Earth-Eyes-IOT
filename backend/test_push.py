import os, firebase_admin
from firebase_admin import credentials, messaging

firebase_admin.initialize_app(credentials.Certificate(os.path.join("secrets", "firebase-adminsdk.json")))
r = messaging.send(messaging.Message(
    topic="alertes-p1",
    notification=messaging.Notification(title="Test EarthEyes", body="Notification de test"),
    android=messaging.AndroidConfig(priority="high",
        notification=messaging.AndroidNotification(channel_id="alertes"))))
print("Envoyé :", r)