# Remplacants simples des modules supprimes (TensorFlow, Earth Engine, PCSE).
# Valeurs identiques a celles que le code d'origine renvoyait en cas d'echec.

def get_ndvi(lat, lon, date_start=None, date_end=None, allow_default=True):
    """NDVI par defaut (plus d'Earth Engine)."""
    return 0.45

def estimate_severity(img=None):
    return 0.15

def predict_disease(img=None, crop_type="tomato"):
    """Diagnostic par photo supprime. Retourne (classe, confiance, severite)."""
    return "Unknown", 0.0, 0.0

def run_wofost_simulation(lat=None, lon=None, crop_type=None, soil_ph=None, clay_pct=None,
                          sand_pct=None, sowing_date_str=None, historical_yields=None):
    """Simulation WOFOST supprimee : rendement par defaut (3500 kg/ha).
    Retourne (rendement, lai, temperature_cumulee, facteur_calibration, confiance_calibration)."""
    return 3500.0, 0.0, 0.0, None, None
