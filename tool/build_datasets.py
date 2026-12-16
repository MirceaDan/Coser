#!/usr/bin/env python3
"""Build maintained geographic and CLDR country-language datasets for Coser.

Sources:
- Natural Earth 110m Admin 0 Countries GeoJSON (Public Domain)
- Unicode CLDR JSON (territoryInfo, Romanian/English territory & language names)

Outputs:
- assets/data/world_map.json
- assets/data/countries_languages.json
"""

import json
import os
import subprocess
import sys
import urllib.request

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT_DIR = os.path.join(ROOT, "assets", "data")

URLS = {
    "ne_countries": "https://raw.githubusercontent.com/nvkelso/natural-earth-vector/master/geojson/ne_110m_admin_0_countries.geojson",
    "territory_info": "https://raw.githubusercontent.com/unicode-org/cldr-json/main/cldr-json/cldr-core/supplemental/territoryInfo.json",
    "ro_territories": "https://raw.githubusercontent.com/unicode-org/cldr-json/main/cldr-json/cldr-localenames-full/main/ro/territories.json",
    "en_territories": "https://raw.githubusercontent.com/unicode-org/cldr-json/main/cldr-json/cldr-localenames-full/main/en/territories.json",
    "ro_languages": "https://raw.githubusercontent.com/unicode-org/cldr-json/main/cldr-json/cldr-localenames-full/main/ro/languages.json",
    "en_languages": "https://raw.githubusercontent.com/unicode-org/cldr-json/main/cldr-json/cldr-localenames-full/main/en/languages.json",
}

# Fallback approximate centroids for microstates / small island territories
# not present as polygons in Natural Earth 110m so they remain tappable on the map.
MICROSTATE_CENTROIDS = {
    "AD": (1.52, 42.55), "AG": (-61.80, 17.07), "AI": (-63.05, 18.22),
    "AS": (-170.70, -14.27), "AW": (-69.97, 12.52), "AX": (19.92, 60.18),
    "BB": (-59.54, 13.19), "BH": (50.55, 26.07), "BL": (-62.83, 17.90),
    "BM": (-64.75, 32.30), "BQ": (-68.26, 12.18), "CC": (96.83, -12.16),
    "CK": (-159.78, -21.23), "CV": (-23.61, 15.12), "CW": (-68.93, 12.17),
    "CX": (105.69, -10.45), "DM": (-61.37, 15.41), "FM": (158.22, 6.92),
    "FO": (-6.91, 61.89), "GD": (-61.68, 12.12), "GG": (-2.58, 49.46),
    "GI": (-5.35, 36.14), "GP": (-61.55, 16.27), "GU": (144.79, 13.44),
    "HK": (114.17, 22.32), "IM": (-4.55, 54.24), "JE": (-2.13, 49.21),
    "KI": (-157.36, 1.87), "KM": (43.33, -11.65), "KN": (-62.78, 17.36),
    "KY": (-81.25, 19.31), "LC": (-60.98, 13.91), "LI": (9.55, 47.17),
    "MC": (7.42, 43.74), "MF": (-63.05, 18.07), "MH": (171.18, 7.13),
    "MO": (113.54, 22.20), "MP": (145.67, 15.10), "MQ": (-61.02, 14.64),
    "MS": (-62.19, 16.74), "MT": (14.38, 35.94), "MU": (57.55, -20.35),
    "MV": (73.22, 3.20), "NF": (167.95, -29.04), "NR": (166.93, -0.52),
    "NU": (-169.87, -19.05), "PF": (-149.41, -17.68), "PM": (-56.33, 46.89),
    "PN": (-128.32, -24.70), "PW": (134.58, 7.51), "RE": (55.54, -21.12),
    "SC": (55.49, -4.68), "SG": (103.82, 1.35), "SH": (-5.71, -15.97),
    "SM": (12.46, 43.94), "ST": (6.61, 0.19), "SX": (-63.05, 18.04),
    "TC": (-71.79, 21.69), "TK": (-171.85, -9.20), "TO": (-175.20, -21.18),
    "TV": (179.20, -7.11), "VA": (12.45, 41.90), "VC": (-61.20, 13.25),
    "VG": (-64.64, 18.42), "VI": (-64.90, 18.34), "WF": (-176.20, -13.77),
    "WS": (-172.10, -13.76), "YT": (45.17, -12.83),
}

# Native autonyms for broad worldwide languages (helps patients identify their language visually)
AUTONYMS = {
    "af": "Afrikaans", "am": "አማርኛ", "ar": "العربية", "az": "Azərbaycan",
    "be": "Беларуская", "bg": "Български", "bn": "বাংলা", "bs": "Bosanski",
    "ca": "Català", "cs": "Čeština", "cy": "Cymraeg", "da": "Dansk",
    "de": "Deutsch", "el": "Ελληνικά", "en": "English", "eo": "Esperanto",
    "es": "Español", "et": "Eesti", "eu": "Euskara", "fa": "فارسی",
    "fi": "Suomi", "fil": "Filipino", "fr": "Français", "ga": "Gaeilge",
    "gl": "Galego", "gu": "ગુજરાતી", "he": "עברית", "hi": "हिन्दी",
    "hr": "Hrvatski", "ht": "Kreyòl ayisyen", "hu": "Magyar", "hy": "Հայերեն",
    "id": "Bahasa Indonesia", "is": "Íslenska", "it": "Italiano", "ja": "日本語",
    "ka": "ქართული", "kk": "Қазақ тілі", "km": "ភាសាខ្មែរ", "kn": "ಕನ್ನಡ",
    "ko": "한국어", "ku": "Kurdî", "ky": "Кыргызча", "lb": "Lëtzebuergesch",
    "lo": "ລາວ", "lt": "Lietuvių", "lv": "Latviešu", "mk": "Македонски",
    "ml": "മലയാളം", "mn": "Монгол", "mr": "मराठी", "ms": "Bahasa Melayu",
    "mt": "Malti", "my": "မြန်မာ", "nb": "Norsk bokmål", "ne": "नेपाली",
    "nl": "Nederlands", "nn": "Norsk nynorsk", "no": "Norsk", "pa": "ਪੰਜਾਬੀ",
    "pl": "Polski", "ps": "پښتو", "pt": "Português", "rm": "Rumantsch",
    "ro": "Română", "ru": "Русский", "rw": "Kinyarwanda", "si": "සිංහල",
    "sk": "Slovenčina", "sl": "Slovenščina", "so": "Soomaali", "sq": "Shqip",
    "sr": "Српски", "sv": "Svenska", "sw": "Kiswahili", "ta": "தமிழ்",
    "te": "తెలుగు", "tg": "Тоҷикӣ", "th": "ไทย", "ti": "ትግርኛ",
    "tk": "Türkmençe", "tl": "Tagalog", "tr": "Türkçe", "uk": "Українська",
    "ur": "اردو", "uz": "Oʻzbek", "vi": "Tiếng Việt", "xh": "isiXhosa",
    "yo": "Yorùbá", "zh": "中文", "zu": "isiZulu",
}

# Regional BCP-47 variants for major pluricentric languages
REGIONAL_VARIANTS = {
    "en": [
        {"bcp47": "en-US", "labelEn": "English (United States)", "labelRo": "Engleză (SUA)"},
        {"bcp47": "en-GB", "labelEn": "English (United Kingdom)", "labelRo": "Engleză (Regatul Unit)"},
        {"bcp47": "en-AU", "labelEn": "English (Australia)", "labelRo": "Engleză (Australia)"},
        {"bcp47": "en-CA", "labelEn": "English (Canada)", "labelRo": "Engleză (Canada)"},
        {"bcp47": "en-IN", "labelEn": "English (India)", "labelRo": "Engleză (India)"},
    ],
    "de": [
        {"bcp47": "de-DE", "labelEn": "German (Germany)", "labelRo": "Germană (Germania)"},
        {"bcp47": "de-AT", "labelEn": "German (Austria)", "labelRo": "Germană (Austria)"},
        {"bcp47": "de-CH", "labelEn": "German (Switzerland)", "labelRo": "Germană (Elveția)"},
    ],
    "es": [
        {"bcp47": "es-ES", "labelEn": "Spanish (Spain)", "labelRo": "Spaniolă (Spania)"},
        {"bcp47": "es-MX", "labelEn": "Spanish (Mexico)", "labelRo": "Spaniolă (Mexic)"},
        {"bcp47": "es-AR", "labelEn": "Spanish (Argentina)", "labelRo": "Spaniolă (Argentina)"},
        {"bcp47": "es-US", "labelEn": "Spanish (United States)", "labelRo": "Spaniolă (SUA)"},
    ],
    "fr": [
        {"bcp47": "fr-FR", "labelEn": "French (France)", "labelRo": "Franceză (Franța)"},
        {"bcp47": "fr-CA", "labelEn": "French (Canada)", "labelRo": "Franceză (Canada)"},
        {"bcp47": "fr-CH", "labelEn": "French (Switzerland)", "labelRo": "Franceză (Elveția)"},
        {"bcp47": "fr-BE", "labelEn": "French (Belgium)", "labelRo": "Franceză (Belgia)"},
    ],
    "pt": [
        {"bcp47": "pt-PT", "labelEn": "Portuguese (Portugal)", "labelRo": "Portugheză (Portugalia)"},
        {"bcp47": "pt-BR", "labelEn": "Portuguese (Brazil)", "labelRo": "Portugheză (Brazilia)"},
    ],
    "ar": [
        {"bcp47": "ar-SA", "labelEn": "Arabic (Saudi Arabia)", "labelRo": "Arabă (Arabia Saudită)"},
        {"bcp47": "ar-EG", "labelEn": "Arabic (Egypt)", "labelRo": "Arabă (Egipt)"},
        {"bcp47": "ar-MA", "labelEn": "Arabic (Morocco)", "labelRo": "Arabă (Maroc)"},
        {"bcp47": "ar-AE", "labelEn": "Arabic (UAE)", "labelRo": "Arabă (EAU)"},
    ],
    "zh": [
        {"bcp47": "zh-CN", "labelEn": "Chinese (Simplified / Mandarin)", "labelRo": "Chineză (Simplificată / Mandarină)"},
        {"bcp47": "zh-TW", "labelEn": "Chinese (Traditional / Taiwan)", "labelRo": "Chineză (Tradițională / Taiwan)"},
        {"bcp47": "zh-HK", "labelEn": "Chinese (Hong Kong)", "labelRo": "Chineză (Hong Kong)"},
    ],
    "it": [
        {"bcp47": "it-IT", "labelEn": "Italian (Italy)", "labelRo": "Italiană (Italia)"},
        {"bcp47": "it-CH", "labelEn": "Italian (Switzerland)", "labelRo": "Italiană (Elveția)"},
    ],
    "nl": [
        {"bcp47": "nl-NL", "labelEn": "Dutch (Netherlands)", "labelRo": "Neerlandeză (Țările de Jos)"},
        {"bcp47": "nl-BE", "labelEn": "Dutch (Belgium)", "labelRo": "Neerlandeză (Belgia)"},
    ],
    "ro": [
        {"bcp47": "ro-RO", "labelEn": "Romanian (Romania)", "labelRo": "Română (România)"},
        {"bcp47": "ro-MD", "labelEn": "Romanian (Moldova)", "labelRo": "Română (Moldova)"},
    ],
}

# Explicit regional language enrichments to ensure CLDR regional languages are never missed
COUNTRY_REGIONAL_BOOST = {
    "ES": ["es", "ca", "eu", "gl"],
    "CH": ["de", "fr", "it", "rm"],
    "BE": ["nl", "fr", "de"],
    "CA": ["en", "fr"],
    "LU": ["lb", "fr", "de"],
    "RO": ["ro", "hu", "de"],
    "MD": ["ro", "ru", "uk"],
    "UA": ["uk", "ru", "ro", "hu"],
    "IN": ["hi", "en", "bn", "te", "mr", "ta", "ur", "gu", "kn", "ml", "pa"],
    "ZA": ["zu", "xh", "af", "en"],
    "SG": ["en", "zh", "ms", "ta"],
    "FI": ["fi", "sv"],
    "IE": ["en", "ga"],
    "GB": ["en", "cy", "gd"],
}


def fetch_json(url: str) -> dict:
    cmd = ["/usr/bin/curl", "-fsSL", url]
    out = subprocess.check_output(cmd, text=True)
    return json.loads(out)


def iso_to_flag(iso2: str) -> str:
    if len(iso2) != 2 or not iso2.isalpha():
        return ""
    return "".join(chr(0x1F1E6 + ord(c) - ord("A")) for c in iso2.upper())


def simplify_ring(ring: list) -> list:
    """Round coordinates to 2 decimals and remove consecutive duplicates."""
    out = []
    for pt in ring:
        x = round(float(pt[0]), 2)
        y = round(float(pt[1]), 2)
        if not out or out[-1][0] != x or out[-1][1] != y:
            out.append([x, y])
    return out


def compute_centroid(polygons: list) -> tuple:
    """Compute approximate centroid from the largest ring by bounding-box area."""
    best_ring = None
    best_area = -1.0
    for poly in polygons:
        if not poly:
            continue
        xs = [p[0] for p in poly]
        ys = [p[1] for p in poly]
        area = (max(xs) - min(xs)) * (max(ys) - min(ys))
        if area > best_area:
            best_area = area
            best_ring = poly
    if not best_ring:
        return (0.0, 0.0)
    cx = sum(p[0] for p in best_ring) / len(best_ring)
    cy = sum(p[1] for p in best_ring) / len(best_ring)
    return (round(cx, 2), round(cy, 2))


def main():
    os.makedirs(OUT_DIR, exist_ok=True)
    print("Fetching Natural Earth 110m & Unicode CLDR datasets...")
    ne = fetch_json(URLS["ne_countries"])
    t_info = fetch_json(URLS["territory_info"])["supplemental"]["territoryInfo"]
    ro_terr = fetch_json(URLS["ro_territories"])["main"]["ro"]["localeDisplayNames"]["territories"]
    en_terr = fetch_json(URLS["en_territories"])["main"]["en"]["localeDisplayNames"]["territories"]
    ro_lang = fetch_json(URLS["ro_languages"])["main"]["ro"]["localeDisplayNames"]["languages"]
    en_lang = fetch_json(URLS["en_languages"])["main"]["en"]["localeDisplayNames"]["languages"]

    # 1. Extract vector polygons from Natural Earth 110m keyed by ISO_A2
    polygons_by_iso2 = {}
    iso3_by_iso2 = {}
    for feat in ne.get("features", []):
        props = feat.get("properties", {})
        iso2 = props.get("ISO_A2", "-99")
        iso3 = props.get("ISO_A3", "-99")
        # Fix Natural Earth well-known -99 quirks (France, Norway, Kosovo, Somaliland, Northern Cyprus)
        if iso2 == "-99":
            iso2 = props.get("ISO_A2_EH", "-99")
        if iso3 == "-99":
            iso3 = props.get("ISO_A3_EH", props.get("ADM0_A3", ""))
        if not iso2 or len(iso2) != 2 or not iso2.isalpha():
            continue
        iso2 = iso2.upper()
        if iso3 and len(iso3) == 3 and iso3.isalpha():
            iso3_by_iso2[iso2] = iso3.upper()

        geom = feat.get("geometry", {})
        gtype = geom.get("type")
        coords = geom.get("coordinates", [])
        rings = []
        if gtype == "Polygon":
            if coords:
                r = simplify_ring(coords[0])
                if len(r) >= 3:
                    rings.append(r)
        elif gtype == "MultiPolygon":
            for poly in coords:
                if poly:
                    r = simplify_ring(poly[0])
                    if len(r) >= 3:
                        rings.append(r)
        if rings:
            polygons_by_iso2.setdefault(iso2, []).extend(rings)

    # 2. Build complete ISO 3166-1 country/territory catalog from CLDR territoryInfo
    countries = []
    used_languages = set()

    for code, info in sorted(t_info.items()):
        # Keep standard 2-letter ISO 3166-1 territories (exclude aggregates like 001, EU, UN, ZZ)
        if len(code) != 2 or not code.isalpha() or code in ("ZZ", "EU", "EZ", "UN", "QO", "XA", "XB"):
            continue
        iso2 = code.upper()
        name_en = en_terr.get(iso2, iso2)
        name_ro = ro_terr.get(iso2, name_en)

        # Parse CLDR languagePopulation
        lang_pop = info.get("languagePopulation", {})
        parsed_langs = []
        for raw_lang, ldata in lang_pop.items():
            # Normalize CLDR subtags (e.g. zh_Hant -> zh, sr_Cyrl -> sr, nb -> nb)
            base = raw_lang.split("_")[0].lower()
            if len(base) > 3:
                continue
            status = ldata.get("_officialStatus", "spoken")
            try:
                pct = float(ldata.get("_populationPercent", 0))
            except (ValueError, TypeError):
                pct = 0.0
            parsed_langs.append((base, status, pct))

        # Sort: official / de_facto_official / official_regional first, then by population %
        status_rank = {
            "official": 0,
            "de_facto_official": 1,
            "official_regional": 2,
            "official_minority": 3,
            "spoken": 4,
        }
        parsed_langs.sort(key=lambda x: (status_rank.get(x[1], 5), -x[2]))

        # Deduplicate keeping highest status, include official + regional + >= 5% spoken (or top 4)
        lang_entries = []
        seen = set()
        for base, status, pct in parsed_langs:
            if base in seen:
                continue
            if status in ("official", "de_facto_official", "official_regional", "official_minority") or pct >= 5.0 or len(lang_entries) < 3:
                seen.add(base)
                lang_entries.append({
                    "code": base,
                    "status": status,
                    "percent": round(pct, 1),
                })
                used_languages.add(base)

        # Apply explicit regional boost if any major regional language was omitted
        for boost_code in COUNTRY_REGIONAL_BOOST.get(iso2, []):
            if boost_code not in seen:
                seen.add(boost_code)
                lang_entries.append({
                    "code": boost_code,
                    "status": "official_regional",
                    "percent": 0.0,
                })
                used_languages.add(boost_code)

        # Centroid: from polygon if present, else microstate centroid table
        polys = polygons_by_iso2.get(iso2)
        if polys:
            cx, cy = compute_centroid(polys)
            has_polygon = True
        elif iso2 in MICROSTATE_CENTROIDS:
            cx, cy = MICROSTATE_CENTROIDS[iso2]
            has_polygon = False
        else:
            cx, cy = (0.0, 0.0)
            has_polygon = False

        countries.append({
            "iso2": iso2,
            "iso3": iso3_by_iso2.get(iso2, ""),
            "nameRo": name_ro,
            "nameEn": name_en,
            "flag": iso_to_flag(iso2),
            "lon": cx,
            "lat": cy,
            "hasPolygon": has_polygon,
            "languages": lang_entries,
        })

    # 3. Build language catalog
    # Always ensure core worldwide languages are included
    used_languages.update(AUTONYMS.keys())
    languages = {}
    for code in sorted(used_languages):
        name_en = en_lang.get(code, code)
        name_ro = ro_lang.get(code, name_en)
        # Capitalize first letter in Romanian
        if name_ro:
            name_ro = name_ro[0].upper() + name_ro[1:]
        autonym = AUTONYMS.get(code, name_en)
        variants = REGIONAL_VARIANTS.get(code, [])
        default_bcp47 = variants[0]["bcp47"] if variants else code
        languages[code] = {
            "code": code,
            "defaultBcp47": default_bcp47,
            "nameRo": name_ro,
            "nameEn": name_en,
            "autonym": autonym,
            "variants": variants,
        }

    # 4. Write compact JSON assets
    map_features = []
    for iso2, rings in sorted(polygons_by_iso2.items()):
        map_features.append({
            "iso2": iso2,
            "rings": rings,
        })

    world_map_path = os.path.join(OUT_DIR, "world_map.json")
    with open(world_map_path, "w", encoding="utf-8") as f:
        json.dump(
            {
                "source": "Natural Earth 110m Admin 0 Countries (Public Domain)",
                "features": map_features,
            },
            f,
            separators=(",", ":"),
        )

    countries_lang_path = os.path.join(OUT_DIR, "countries_languages.json")
    with open(countries_lang_path, "w", encoding="utf-8") as f:
        json.dump(
            {
                "source": "Unicode CLDR territoryInfo & localeDisplayNames (ro/en) + ISO 3166-1",
                "countries": countries,
                "languages": languages,
            },
            f,
            ensure_ascii=False,
            separators=(",", ":"),
        )

    print(
        f"Built datasets: {len(countries)} countries/territories, "
        f"{len(map_features)} vector map polygons, {len(languages)} languages."
    )
    print(f"world_map.json: {os.path.getsize(world_map_path) / 1024:.1f} KB")
    print(f"countries_languages.json: {os.path.getsize(countries_lang_path) / 1024:.1f} KB")


if __name__ == "__main__":
    main()
