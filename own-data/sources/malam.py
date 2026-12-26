"""Bukti sesebuah kedai buka lewat malam, daripada nama dan jenisnya sahaja.

Waktu operasi sebenar (laman rasmi atau pengguna) sentiasa mengatasi tekaan ini; lihat own_data_night_v1.
    "name"   nama kedai sendiri menyatakannya: "Restoran Al-Haj 24 Jam", "Burger Larut Malam"
    "type"   jenis kedai yang biasanya buka malam: gerai burger, mamak, nasi kandar, tomyam, lok-lok, sup gearbox
    ""       tiada bukti
"""
import re

SAYS = re.compile(r"\b24 ?(jam|hours?|hrs?|h)\b|\b24 ?/ ?7\b|24 ?hours|24 ?jam|mid ?night|(tengah|larut|lewat|siang) malam|late ?night|till late|sampai pagi|"
                  r"burung hantu|night ?owl|\bsupper\b|day (and|&|n) night|宵夜|夜宵|深夜|半夜|24小时", re.I)
KIND = re.compile(r"burger|mamak|nasi kandar|\bmaju\b(?! jaya)|\bq'? ?bistro|tom ?yam|\blok[ -]?lok\b|碌碌|gear ?box|sup tulang", re.I)
# Rangkaian dan restoran burger dalam pusat beli-belah: tutup jam 10 malam. Pasar malam pula habis sebelum tengah malam.
NOT = re.compile(r"burger king|my ?burger ?lab|carl'?s|five guys|shake shack|wendy|a ?& ?w\b|mc ?donald|pasar malam|night market|midnight in|supper club|\bmall\b|sarapan|"
                 r"breakfast|kantin|canteen|kafeteria|cafeteria|sekolah|universiti", re.I)
INDOORS = re.compile(r"\b(mall|shopping|aeon|lotus'?s|mydin|ioi city|pyramid|1 utama|airport|klia)\b", re.I)


def night(name, address=""):
    if SAYS.search(name) and not re.search(r"pasar malam|supper club", name, re.I): return "name"
    return "type" if KIND.search(name) and not NOT.search(name) and not INDOORS.search(address) else ""
