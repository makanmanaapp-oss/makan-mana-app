"""Kawasan yang diliputi: empat negeri, dibahagi mengikut poskod.

Kuala Lumpur dan Putrajaya di tengah Selangor, dan negeri jiran, tidak termasuk.
"""
import re

# (barat, selatan, timur, utara): kotak muat turun sahaja. Poskod yang menentukan kawasan.
BOX = {"Selangor": (100.75, 2.55, 102.00, 3.90), "Negeri Sembilan": (101.65, 2.35, 102.75, 3.32),
       "Terengganu": (102.35, 3.85, 103.65, 5.95), "Kelantan": (101.30, 4.50, 102.75, 6.30)}

# Baris kemudian mengatasi baris sebelumnya.
TOWNS = {
    "Selangor": {
        "Shah Alam": "40000-40999 42450", "Setia Alam": "40170", "Klang": "41000-42199", "Kapar": "42200-42299", "Puncak Alam": "42300-42399",
        "Telok Panglima Garang": "42500-42599", "Jenjarom": "42600-42699", "Banting": "42700-42799", "Tanjong Sepat": "42800-42899",
        "Pulau Indah": "42900-42999", "Kajang": "43000-43099", "Hulu Langat": "43100-43199", "Cheras (Selangor)": "43200-43299",
        "Seri Kembangan": "43300-43499", "Semenyih": "43500-43599", "Bangi": "43600-43699", "Beranang": "43700-43799",
        "Dengkil": "43800-43899", "Sepang": "43900-43999 64000-64999", "Kuala Kubu Bharu": "44000-44299", "Batang Kali": "44300-44399",
        "Kuala Selangor": "45000-45099 45700-45899", "Sabak Bernam": "45100-45299", "Sungai Besar": "45300-45399", "Sekinchan": "45400-45499",
        "Tanjong Karang": "45500-45599", "Bestari Jaya": "45600-45699", "Petaling Jaya": "46000-46999 47300-47399 47400 47410 47800-47839",
        "Sungai Buloh": "47000-47099", "Puchong": "47100-47199", "Subang": "47200-47299", "Subang Jaya": "47500-47699",
        "Rawang": "48000-48099 48300-48399", "Batu Arang": "48100-48199", "Serendah": "48200-48299", "Cyberjaya": "63000-63999",
        "Ampang": "68000-68099", "Batu Caves": "68100-68199"},
    "Negeri Sembilan": {
        "Seremban": "70000-70999 71450-71499", "Port Dickson": "71000-71149 71250-71299", "Linggi": "71150-71199", "Rantau": "71200-71249",
        "Rembau": "71300-71449", "Tanjong Ipoh": "71500-71599", "Jelebu": "71600-71699", "Mantin": "71700-71749", "Lenggeng": "71750-71759",
        "Nilai": "71760-71899", "Labu": "71900-71999", "Kuala Pilah": "72000-72099 72500-72599", "Bahau": "72100-72299",
        "Simpang Pertang": "72300-72499", "Tampin": "73000-73099", "Johol": "73100-73199", "Gemencheh": "73200-73399", "Gemas": "73400-73499",
        "Rompin": "73500-73599"},
    "Terengganu": {
        "Kuala Terengganu": "20000-21399", "Bukit Payong": "21400-21499", "Sungai Tong": "21500-21599", "Marang": "21600-21699",
        "Kuala Berang": "21700-21799", "Ajil": "21800-21899", "Jerteh": "22000-22099", "Permaisuri": "22100-22199", "Besut": "22200-22399",
        "Dungun": "23000-23099 23200-23299", "Paka": "23100-23199", "Al Muktafi Billah Shah": "23300-23499", "Kemaman": "24000-24099",
        "Kijal": "24100-24199", "Kemasik": "24200-24299", "Kerteh": "24300-24399"},
    "Kelantan": {
        "Kota Bharu": "15000-16009 16100-16199", "Bachok": "16010-16079 16090-16099 16300-16399", "Tumpat": "16080 16200-16249",
        "Wakaf Bharu": "16250-16299", "Melor": "16400-16449", "Ketereh": "16450-16499", "Selising": "16500-16599", "Pulai Chondong": "16600-16699",
        "Pasir Puteh": "16700-16899", "Pasir Mas": "17000-17199", "Rantau Panjang": "17200-17299", "Tanah Merah": "17500-17599",
        "Jeli": "17600-17799", "Kuala Krai": "18000-18199", "Dabong": "18200-18299", "Gua Musang": "18300-18399", "Temangan": "18400-18499",
        "Machang": "18500-18599"},
}

# Nama lain bagi pekan yang sama, seperti yang ditulis dalam alamat.
ALIAS = {
    "Setia Alam": "setia city", "Klang": "port klang|pelabuhan klang|bandaraya klang|meru", "Petaling Jaya": r"sunway pyramid|bandar sunway|pj[us] ?\d+",
    "Subang Jaya": r"usj ?\d*|uep subang", "Bangi": "bandar baru bangi", "Seri Kembangan": "sri kembangan|serdang|balakong", "Rawang": "bukit beruntung|bukit sentosa",
    "Ampang": "ampang jaya|pandan indah|hulu kelang|ulu kelang|melawati", "Batu Caves": "selayang|gombak", "Kuala Kubu Bharu": "kuala kubu baru",
    "Tanjong Karang": "tanjung karang", "Tanjong Sepat": "tanjung sepat", "Telok Panglima Garang": "teluk panglima garang", "Kapar": "", "Sepang": "klia|salak tinggi",
    "Kuala Selangor": "jeram|ijok", "Seremban": "rasah|ampangan|senawang|sendayan|sikamat|paroi|temiang", "Port Dickson": "si rusa|lukut|teluk kemang",
    "Jelebu": "kuala klawang|titi", "Bahau": "jempol|serting", "Kuala Terengganu": "kuala nerus|gong badak|k\\.? ?terengganu|batu rakit|seberang takir|manir",
    "Bukit Payong": "bukit payung", "Besut": "kuala besut|kampung raja", "Jerteh": "jertih", "Permaisuri": "setiu", "Dungun": "kuala dungun", "Paka": "kuala paka",
    "Kemaman": "cukai|chukai", "Kerteh": "kertih", "Al Muktafi Billah Shah": "ketengah jaya", "Kota Bharu": r"kota baru|kota bahru|kubang kerian|pengkalan chepa|kb",
    "Bachok": "jelawat", "Tumpat": "pengkalan kubor|palekbang", "Wakaf Bharu": "wakaf baharu|wakaf baru", "Pasir Puteh": "cherang ruku|semerak",
}
# Pekan Selangor yang berkongsi poskod dengan Kuala Lumpur: nama tempat menentukannya.
SHARED = {"petaling jaya": "Petaling Jaya", "subang jaya": "Subang Jaya", "sungai buloh": "Sungai Buloh", "shah alam": "Shah Alam", "ampang": "Ampang",
          "ampang jaya": "Ampang", "pandan indah": "Ampang", "hulu kelang": "Ampang", "melawati": "Ampang", "gombak": "Batu Caves"}

# Daerah di Selangor bagi setiap kawasan poskod (anggaran: poskod kadang-kadang merentas sempadan daerah).
DISTRICT = {town: district for district, names in {
    "Petaling": "Shah Alam|Setia Alam|Petaling Jaya|Subang|Subang Jaya|Puchong|Seri Kembangan|Sungai Buloh", "Klang": "Klang|Kapar|Pulau Indah",
    "Kuala Selangor": "Puncak Alam|Kuala Selangor|Tanjong Karang|Bestari Jaya", "Kuala Langat": "Telok Panglima Garang|Jenjarom|Banting|Tanjong Sepat",
    "Hulu Langat": "Kajang|Hulu Langat|Cheras (Selangor)|Semenyih|Bangi|Beranang|Ampang", "Sepang": "Dengkil|Sepang|Cyberjaya",
    "Hulu Selangor": "Kuala Kubu Bharu|Batang Kali|Serendah", "Sabak Bernam": "Sabak Bernam|Sungai Besar|Sekinchan", "Gombak": "Rawang|Batu Arang|Batu Caves",
}.items() for town in names.split("|")}

AREA, STATE = {}, {}  # poskod -> kawasan, kawasan -> negeri
for _state, _towns in TOWNS.items():
    for _town, _codes in _towns.items():
        STATE[_town] = _state
        for _part in _codes.split():
            _first, _, _last = _part.partition("-")
            AREA |= {f"{c:05d}": _town for c in range(int(_first), int(_last or _first) + 1)}
AREA |= {"40170": "Setia Alam", "16080": "Tumpat"}
OTHER = "-"

_name = lambda town: "|".join(filter(None, [re.escape(town.replace(" (Selangor)", "")), ALIAS.get(town, "")]))
# Alamat yang menyebut kawasannya sendiri dipercayai walaupun poskodnya silap taip. Di luar Selangor, nama negeri pun cukup;
# "Selangor" tidak cukup kerana ramai di Kuala Lumpur menulisnya.
SAYS = {t: re.compile(rf"\b({_name(t)}{'' if s == 'Selangor' else '|' + s})\b", re.I) for t, s in STATE.items()}
_order = sorted(STATE, key=lambda t: -len(t))
_any = re.compile("|".join(rf"(?P<t{i}>\b(?:{_name(t)})\b)" for i, t in enumerate(_order)), re.I)
# Tempat di luar empat negeri: jika alamat menyebutnya, pin itu di tempat yang salah.
OUTSIDE = re.compile(r"\b(kuala lumpur|setapak|kepong|putrajaya|johor|penang|pulau pinang|ipoh|perak|melaka|malacca|kuantan|pahang|kedah|perlis|sabah|sarawak|"
                     r"kuching|labuan|singapore|singapura|thailand|narathiwat|bentong|temerloh|muar|segamat|batu pahat|taiping|alor setar|langkawi)\b", re.I)
_street = re.compile(r"\b(jalan|jln|jl|lorong|lrg|persiaran|lebuhraya|lebuh|taman|tmn|kampung|kg|flat|apartment|pangsapuri|plaza|restoran|kedai|bandar baru) [^,]*", re.I)


def own_area(address, code):
    """Kawasan menurut alamatnya sendiri; None jika tiada poskod, OTHER jika di luar empat negeri."""
    if address.get("country") not in (None, "MY"): return OTHER
    if not code or code in AREA: return AREA.get(code)
    shared = code[0] in "56" and address.get("region") in (None, "MY-10")
    return shared and SHARED.get((address.get("locality") or "").lower()) or OTHER


def covered(at):
    return any(w - .03 <= at[1] <= e + .03 and s - .03 <= at[0] <= n + .03 for w, s, e, n in BOX.values())


def towns(text):
    """Pekan kita yang disebut dalam alamat, tanpa nama jalan dan taman ("Jalan Klang Lama" bukan Klang)."""
    return {_order[int(m.lastgroup[1:])] for m in _any.finditer(_street.sub(" ", text))}


def outside(text):
    return bool(OUTSIDE.search(_street.sub(" ", text)))
