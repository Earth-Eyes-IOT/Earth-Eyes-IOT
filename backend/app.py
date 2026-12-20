"""
EarthEyes / TerroirAI FastAPI Server.
Provides resilient crop rotation recommendations and farm diagnostic API.
"""
from main import app

if __name__ == "__main__":
    import os
    import uvicorn
    # 0.0.0.0 : le téléphone et le Raspberry Pi doivent pouvoir joindre le serveur sur le réseau local.
    uvicorn.run("app:app", host=os.getenv("HOST", "0.0.0.0"), port=int(os.getenv("PORT", "8000")),
                reload=os.getenv("RELOAD", "true").lower() == "true")
