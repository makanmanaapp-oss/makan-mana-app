# Panduan senarai kedai

Isi banyak kedai sekali gus, semak, kemudian masukkan sebagai **draf** dalam
Control Center. Tiada langkah di sini yang menerbitkan kedai kepada orang awam.

## 1. Isi templat

Buat salinan `templat-kedai.csv`, buka dengan Excel atau Google Sheets, padam dua
baris CONTOH, dan isi satu kedai bagi setiap baris (maksimum 1,000 bagi satu fail).
Simpan sebagai **CSV UTF-8**.

| Lajur | Wajib | Isi |
| --- | --- | --- |
| nama_kedai | Ya | Nama pada papan tanda |
| cawangan | | Contoh: Bangsar |
| alamat | Ya | Nombor dan jalan |
| kawasan, bandar, poskod | | Poskod 5 digit |
| negeri | Ya | Contoh: Selangor, Kuala Lumpur, Pulau Pinang |
| latitude, longitude | Ya | Sekurang-kurangnya 4 tempat perpuluhan, contoh 3.1390 dan 101.6869 |
| jenis_makanan | Ya | Satu jenis utama, contoh Melayu, Mamak, Kopitiam |
| tag_masakan | | Asingkan dengan `;`, contoh `nasi lemak; sambal` |
| harga | | bajet / sederhana / premium / mewah / tidak pasti |
| halal | | halal disahkan / milik muslim / tiada babi / tidak halal / tidak pasti |
| bukti_halal, tarikh_semak_halal | Untuk "halal disahkan" | Nombor sijil, dan tarikh semakan seperti 2027-01-31 |
| telefon, instagram, tiktok | | |
| status | | buka / tutup sementara |
| sumber | Ya | lawatan sendiri / pemilik kedai |

- Jika tidak pasti tentang halal, tulis "tidak pasti". Jangan teka.
- Ambil lokasi dengan GPS telefon di hadapan kedai. Jangan salin data daripada
  Google Maps atau aplikasi lain; data itu bukan milik kita.
- Repo ini awam. Jangan masukkan senarai kedai sebenar ke dalamnya.

## 2. Semak

```bash
node own-data/semak-kedai.mjs own-data/senarai.csv
```

Alat ini menyebut nombor baris dan masalahnya. Ia tidak menyambung ke pangkalan data.
Apabila bersih, hasilkan fail SQL:

```bash
node own-data/semak-kedai.mjs own-data/senarai.csv --admin EMEL_ADMIN --hak "Lawatan pasukan Januari 2027"
```

`--hak` ialah catatan asal data dan disimpan sebagai rekod.

## 3. Masukkan sebagai draf

Pangkalan data Control Center sudah mempunyai semua migrasi peta (`20261102181343`,
`20261224110000`, `20261224110100`, `20261224120000`) sejak 24 Disember 2026. Ia
dijalankan terus sebagai SQL, jadi ia tidak tersenarai dalam sejarah migrasi Supabase.
Pangkalan data lain perlu menjalankannya dahulu, mengikut urutan nama fail dalam
`supabase/migrations/`.

1. Jalankan fail SQL tadi dalam SQL Editor. Ia hanya menyimpan senarai dan
   menunjukkan status setiap baris: `ready`, `error` atau `duplicate`.
2. `duplicate` bermaksud sudah ada kedai bernama sama dalam 200 meter, atau dengan
   alamat yang sama. Ia tidak digabungkan. Jika memang kedai lain:

   ```sql
   select public.own_data_import_decide_v1(b.id, 12, 'not_duplicate', b.created_by)
     from own_data_private.place_import_batches b where b.request_id='ID_DALAM_FAIL';
   ```

   Gantikan 12 dengan nombor baris. Guna `'skip'` untuk mengabaikan baris itu.
3. Buang tanda `--` pada tiga baris terakhir fail SQL dan jalankan semula. Baris
   `ready` menjadi draf dalam daftar kedai. Menjalankannya dua kali tidak
   menggandakan kedai.

Untuk membaiki baris `error`, betulkan CSV dan ulang dari langkah 2. Kedai yang
sudah masuk akan ditanda `duplicate`, jadi ia tidak dicipta semula.

## 4. Terbitkan

1. Semak draf dan terbitkan dalam Control Center seperti biasa. Langkah itu yang
   memberi ID tetap kedai.
2. Peta data sendiri membaca salinan awam yang berasingan. Buka halaman kedai itu
   dalam Control Center dan tekan **Terbitkan ke peta** di bawah borang. Panel itu
   menunjukkan apa yang orang awam akan nampak. Selepas mengubah data kedai, tekan
   **Kemas kini peta**; peta tidak berubah sendiri.

Kod butang ini sudah berada dalam `main` repo Control Center, tetapi repo itu tidak
memasang `main` secara automatik. Ia juga dimatikan sehingga
`OWN_DATA_MAP_PUBLISH_ENABLED=true` ditetapkan pada pelayan.

## Sumber terbuka (banyak kedai sekali gus)

Selain senarai sendiri, kedai boleh diambil daripada data terbuka Overture Maps
(gabungan Meta, Microsoft, Foursquare dan lain-lain; bukan Google). Lesennya
membenarkan guna semula dengan kredit. Kedai ini **belum disemak**: aplikasi
menandanya "Belum disahkan", dan status halal serta harga tidak pernah diteka.

```bash
pip install pyarrow requests numpy scipy
python3 own-data/sources/ambil_overture.py --keluar own-data/sumber --simpanan own-data/sumber/places.parquet
```

Hasilnya `sumber-kedai.json` untuk dimuat naik dan `sumber-kedai.csv` untuk dibaca.
Folder itu tidak masuk ke Git. Liputannya seluruh Selangor, Negeri Sembilan, Terengganu dan
Kelantan (91 pekan). Pekan ditentukan oleh poskod; untuk menambah negeri, tambah poskod dan
kotak koordinatnya dalam `own-data/sources/kawasan.py`. Kuala Lumpur dan Putrajaya tidak termasuk.

Kedai yang alamatnya menyebut tempat lain, atau yang poskodnya lebih 20 km dari pinnya, ditolak.

Peniaga kecil sering tersalah pilih jenis di Facebook ("kedai runcit", "arked", "taman"). `own-data/sources/gerai.py`
menyelamatkan warung, gerai, pasar malam, pasar tani, pasar pagi dan medan selera berdasarkan namanya. Bazar Ramadan,
dobi, pembekal, hotel dan perabot tidak pernah diterima. `EVERYTHING` dalam `ambil_overture.py` menyenaraikan kawasan
yang mahu semua kedainya, termasuk yang kurang pasti (sekarang Puncak Alam).

Dalam Control Center, buka **Place Data → Sumber Kedai**:

1. Muat naik fail JSON. Semua kedai masuk dalam keadaan tersembunyi. Jika sambungan
   terputus, tekan sekali lagi untuk sambung.
2. Tekan **Tunjukkan** bagi setiap kawasan. 0.6 ke atas ialah pilihan biasa; di bawah
   itu lebih banyak kedai yang mungkin sudah tutup.
3. **Buang** kedai yang salah. Ia kekal dibuang walaupun fail baharu dimuat naik.
4. **Jadikan draf** untuk kedai yang mahu disemak. Selepas dilengkapkan dan
   diterbitkan ke peta, rekod sumbernya diganti secara automatik.

Muat naik keluaran baharu beberapa bulan sekali; keputusan anda dikekalkan.

### Cawangan francais dari laman rasmi

Data terbuka tertinggal sebahagian cawangan francais. Skrip ini membandingkan senarai cawangan
rasmi 27 rangkaian dengan senarai kita dan mengeluarkan yang belum ada:

```bash
python3 own-data/sources/ambil_cawangan.py --kedai own-data/sumber/sumber-kedai.json \
  --tempat own-data/sumber/places.parquet --keluar own-data/sumber
```

`places.parquet` ialah data Overture yang disimpan oleh `ambil_overture.py --simpanan`. Rangkaian dan
lamannya ada dalam `own-data/sources/rangkaian.py`. Peraturannya:

- Hanya nama, alamat dan kedudukan yang diterbitkan oleh rangkaian itu sendiri, atau oleh All The
  Places (CC0). Kedudukan daripada pautan Google Maps atau Waze di laman mereka tidak digunakan.
- Jika laman tidak memberi kedudukan, cawangan diletakkan berdasarkan bangunan atau nombor kedai
  berjiran dalam data terbuka (biasanya dalam 100 m). Yang tidak pasti ditinggalkan dan disenaraikan
  sebagai "lokasi tidak pasti" dalam CSV.
- Laman yang menolak robot tidak dibaca: ZUS, Gigi, Starbucks, Domino's, Kenny Rogers dan HWC.
  Cawangan mereka datang daripada data terbuka sahaja.

`cawangan-rasmi.json` ada dua senarai. Muatkan selepas `sumber-kedai.json`, mengikut susunan ini,
kemudian tunjukkan semula setiap kawasan:

```sql
-- "places": cawangan baharu. Hantar senarai penuh; cawangan yang laman itu tidak lagi senaraikan disembunyikan.
select public.own_data_official_load_v1('<ID admin>', '<release>', '<places>');
-- "confirmed": kedai lama yang disahkan oleh laman rasmi, dengan keyakinan yang dinaikkan.
select public.own_data_source_load_v1('<ID admin>', '<release sumber-kedai.json>', '<confirmed>');
```

### Senarai cawangan sendiri (ZUS dan McDonald's)

Untuk rangkaian yang lamannya tidak boleh dibaca, sediakan CSV sendiri dengan lajur `nama, alamat, negeri, sumber`
(`official:zuscoffee.com` jika disalin dari laman rasmi, atau kosong). Semua negeri di Malaysia diterima:

```bash
python3 own-data/sources/ambil_overture.py --keluar own-data/sumber --malaysia own-data/sumber/malaysia.parquet
python3 own-data/sources/ambil_senarai.py --senarai zus.csv --jenama "ZUS Coffee" --corak "^\W*zus\b|\bzus coffee\b" \
  --kedai own-data/sumber/sumber-kedai.json --tempat own-data/sumber/malaysia.parquet --jenis Kopi \
  --keluar own-data/sumber --keluaran 2026-12-26.0
```

Koordinat dalam CSV (lajur `lat`, `lng`) hanya dipakai untuk mengukur ketepatan dan tidak disimpan, kerana koordinat
begini lazimnya disalin daripada Google Maps. Lokasi datang daripada rekod terbuka cawangan itu, bangunannya, atau nombor
berjiran di jalan yang sama. Yang tidak pasti disenaraikan sebagai "lokasi tidak pasti".

Jika rangkaian itu sendiri menyiarkan kedudukan cawangannya (contoh direktori rasmi McDonald's), tambah lajur `titik`:

- `rasmi`: pin itu disalin dari laman mereka. Ia disimpan selepas disemak dengan alamatnya.
- `salah`: pin mereka diketahui salah. Ia tidak dipakai, dan rekod yang menyalinnya dibuang.
- Lajur `rekod_dipilih` (pilihan): id rekod data terbuka yang dipilih dengan tangan.

Senarai yang ada lajur `titik` dianggap lengkap, jadi beberapa pin bagi satu cawangan dicantum menjadi satu. Tambah
`cawangan-rasmi.json` selepas `--kedai` jika rangkaian itu turut ada dalam `rangkaian.py`, dan `--bukan kiosk` untuk
mengecualikan nama tertentu. Selepas `gabung.py`, bina waktu dengan `ambil_waktu.py --kedai own-data/sumber/kedai-siap.json`.

### Senarai yang merujuk rekod data terbuka (mamak dan tomyam)

Senarai yang sudah membawa ID Overture tidak perlu dicari lokasinya. Sediakan CSV dengan lajur `rekod` (satu atau
lebih ID, dipisah ruang), `negeri`, `jenis` (kosong = ikut nama) dan `tanda` (kata carian tambahan), kemudian:

```bash
python3 own-data/sources/ambil_rekod.py --senarai mamak-tomyam.csv --nama mamak-tomyam \
  --tempat own-data/sumber/malaysia.parquet --keluar own-data/sumber --keluaran 2026-12-26.0 \
  --kedai own-data/sumber/sumber-kedai.json own-data/sumber/cawangan-rasmi.json own-data/sumber/senarai-zus-coffee.json
```

Nama, alamat, lokasi dan lesen diambil daripada rekod asal, bukan daripada senarai itu. Ditolak: keyakinan di bawah 0.3,
kedai yang ditanda tutup, katering, pin yang jauh daripada poskod atau pekannya sendiri, dan salinan kedai yang sudah ada.
Semua keputusan ada dalam `senarai-mamak-tomyam.csv`. Kedai dalam senarai yang keyakinannya 0.3 hingga 0.6 dipapar juga,
walaupun kawasannya sudah penuh. `gabung.py` menyenaraikannya sebagai `always`; jalankan ini selepas `own_data_source_show_v1`:

```sql
update public.own_data_source_places set status = 'visible'
where status = 'hidden' and source_place_id in ('src-<ID dalam always>');
```

### Kedai daripada OpenStreetMap

Lajur `rekod` boleh juga `node/123` atau `way/123` jika rekod OpenStreetMap diberi dengan `--osm`:

```bash
curl -A "open-data-check/1.0" -o osm.json "https://api.openstreetmap.org/api/0.6/nodes.json?nodes=123,456"
python3 own-data/sources/ambil_rekod.py --senarai osm.csv --osm osm.json --nama osm-mamak-tomyam ...
```

Waktu operasinya ditulis ke `waktu-osm-mamak-tomyam.json`, untuk `own_data_hours_load_v1`. Kedai yang sudah ada dalam
sumber lain tidak ditambah, tetapi waktu OpenStreetMap diberi kepadanya jika namanya sama tepat (atau rangkaiannya sama).

Sentiasa beri `--waktu waktu-kedai.json` dan semua fail `waktu-osm-*.json` yang sudah dimuat. Waktu laman rasmi tidak
ditindih, dan waktu OpenStreetMap yang lama disalin ke fail baharu. Tanpa itu, `own_data_hours_load_v1` membuangnya, kerana
ia menganggap satu fail sebagai senarai penuh bagi sumber itu.

### Semak pendua dengan mata

Nama hidangan ("Nasi Ayam") dan nama tempat ("Klebang") tidak dikira sebagai nama kedai. Peraturan itu masih boleh silap, jadi
semak `senarai-<nama>.csv`: lajur `nama_rekod` ialah kedai dalam senarai, dan `nama` ialah kedai yang dianggap sama. Untuk
kedai yang sebenarnya berlainan, tambah lajur `semak` dalam CSV asal dan tulis `beza`. Untuk pendua yang terlepas (biasanya
kerana ejaan), buang barisnya.

Lesennya ODbL 1.0. Pemilik menerima syaratnya pada 26 Disember 2026:

- **Kredit** "© OpenStreetMap contributors" mesti kekal pada peta, butiran kedai, senarai waktu makan dan halaman Privasi.
- **Perkongsian:** senarai kedai yang mencampurkan data ini mesti diberi di bawah ODbL kepada sesiapa yang memintanya.
  Ini tentang nama, alamat, lokasi dan waktu kedai sahaja, bukan akaun, undian atau kiriman pengguna.
- Setiap kedai menyimpan nombor rekodnya, contohnya `openstreetmap:node/123`, dan lesen `ODbL-1.0`.

Untuk berhenti memakai data ini, sorokkan kedainya dan buang waktunya:

```sql
update public.own_data_source_places set status = 'hidden' where license = 'ODbL-1.0' and status = 'visible';
with gone as (delete from own_data_private.hours_sources where source = 'openstreetmap.org' returning place_id)
select own_data_private.hours_recount(place_id) from gone;
```

### Gabung, sasaran dan kedai yang kurang pasti

```bash
python3 own-data/sources/gabung.py --folder own-data/sumber
```

Skrip ini menggabungkan semua senarai menjadi `kedai-siap.json` dan `kedai-siap.csv`, dan mencetak jumlah setiap negeri
dan daerah. Sasarannya 5,000 bagi setiap daerah di Selangor dan 10,000 bagi negeri lain. Kawasan yang sudah cukup hanya
memaparkan rekod berkeyakinan 0.6 ke atas; yang belum cukup turut memaparkan 0.3 hingga 0.6. `least` dalam fail itu ialah
had bagi setiap kawasan, untuk argumen terakhir `own_data_source_show_v1`. Kedai di bawah 0.6 sentiasa diletakkan selepas
kedai yang lebih pasti dalam cadangan (migrasi `20261230100000`), tetapi masih ada pada peta dan dalam carian.

## Kategori "Sarapan", "Tengah hari" dan "Tengah malam"

Tiga jubin di Home dan tiga penapis di peta menyenaraikan kedai mengikut waktu makan. Hanya satu penapis boleh dipilih
pada satu masa. Waktu di bawah ialah waktu Malaysia.

| Kategori | Dikira buka jika | Hari yang disemak |
| --- | --- | --- |
| Sarapan | Buka sekurang-kurangnya 30 minit antara 6 hingga 10 pagi | Esok, mulai jam 11 pagi |
| Tengah hari | Buka sekurang-kurangnya 30 minit antara 12 hingga 2 petang | Esok, mulai jam 3 petang |
| Tengah malam | Buka lepas 12 malam | Malam semalam, sehingga jam 6 pagi |

Kedai serbaneka disenaraikan selepas tempat makan (juga dalam "berdekatan"), dan tidak pernah keluar dalam spin.

Ada tiga jenis bukti, dan aplikasi sentiasa menyatakan yang mana satu:

| Bukti | Maksud | Apa yang pengguna nampak |
| --- | --- | --- |
| `hours` | Waktu operasinya diketahui | Waktu sebenar pada hari itu |
| `name` | Namanya menyebutnya, contoh "Sarapan Pagi", "24 Jam", "Larut Malam" | "Waktu sebenar belum diketahui" |
| `type` | Jenis kedai atau hidangannya, contoh roti canai (sarapan), nasi campur (tengah hari), gerai burger (malam) | "Biasanya buka. Waktu sebenar belum diketahui" |

- Waktu yang diketahui sentiasa menang. Kedai roti canai yang waktunya bermula jam 12 tidak disenaraikan untuk sarapan.
- `name` dan `type` ialah tekaan. Untuk malam, `own-data/sources/malam.py` menetapkannya semasa fail dibina, jadi ubah
  peraturan di situ, bina semula dan muat naik semula. Untuk sarapan dan tengah hari, pangkalan data mengiranya sendiri
  dalam lajur `breakfast` dan `lunch` melalui `own_data_meal_guess_v1`, termasuk bagi kedai yang ditambah kemudian.
  Mengubah fungsi itu tidak mengira semula baris lama; tetapkan semula ungkapan lajurnya dalam migrasi baharu.
- Tekaan sarapan diuji dengan kedai yang waktunya diketahui: 94% memang buka pagi, berbanding 47% bagi kedai lain.
  Kedai tomyam tidak diteka untuk tengah hari kerana kebanyakannya buka petang.
- Cara terbaik menukar tekaan kepada fakta ialah **Tambah waktu kedai** pada halaman kedai.

Pangkalan data menjawabnya melalui `own_data_meal_v1` (senarai, terdekat dahulu) dan `own_data_area_v2` dengan `p_meal`
(peta), dalam migrasi `20270102100000`. `own_data_night_v1` dan `p_night` kekal untuk aplikasi yang sudah dipasang.

## Waktu kedai

Data terbuka tidak membawa waktu operasi. Waktu awal bagi beberapa rangkaian besar diambil
dari laman rasmi mereka (lihat bawah), dan pengguna mengisi yang lain. Pada halaman
kedai ada butang **Tambah waktu kedai** (perlu log masuk). Peraturannya:

- Waktu sesuatu hari dipaparkan hanya apabila **dua orang berbeza** memberi jawapan yang
  sama tepat. Sebelum itu aplikasi hanya menyebut bilangan orang yang sudah menjawab.
- Jika jawapan berubah, yang paling ramai dipilih; jika seri, yang terbaharu.
- Satu orang satu undi bagi setiap kedai (boleh diubah), dan paling banyak 30 kedai sehari.
- Waktu dari laman rasmi mengisi hari yang belum dipersetujui pengguna. Jika dua orang
  memberi jawapan lain yang sama, jawapan mereka menggantikannya.
- Waktu yang ditetapkan oleh admin mengatasi kedua-duanya. Waktu kedai yang diterbitkan dari
  Control Center turut dibawa masuk, bersama undian kedai sumber yang digantikannya.

Undian ada dalam `own_data_private.hours_votes` (tidak boleh dibaca umum; akaun disimpan
sebagai cincangan), dan hasilnya dalam `public.own_data_hours`. Fungsi Supabase
`waktu-kedai` menyemak log masuk aplikasi, kemudian memanggil pangkalan data. Ia dipasang
dengan `verify_jwt` dimatikan kerana ia menyemak log masuk sendiri.

Kelulusan admin belum ada halaman dalam Control Center. Buat masa ini, dalam SQL Editor
Supabase:

```sql
-- Kedai yang ada jawapan tetapi belum cukup sepadan, atau berbeza daripada laman rasmi
select * from public.own_data_hours_review_v1();

-- Tetapkan waktu: tujuh hari bermula Isnin, minit dari tengah malam.
-- [] = tutup, [[600,1320]] = 10 pagi hingga 10 malam, null = tidak pasti.
select public.own_data_hours_set_v1('<ID admin>', '<ID kedai>',
  '[[],[[600,1320]],[[600,1320]],[[600,1320]],[[600,1320]],[[600,1320]],[[600,1320]]]');
```

Hantar `null` sebagai waktu untuk kembali kepada undian pengguna.

Pusingan, cadangan dan Home menggunakan waktu ini: kedai yang diketahui tutup tidak dicadangkan.
Kedai yang waktunya tidak diketahui masih boleh keluar, dengan label "Waktu tidak disahkan".

### Waktu dari laman rasmi rangkaian

```bash
python3 own-data/sources/ambil_waktu.py --keluar own-data/sumber \
  --kedai own-data/sumber/sumber-kedai.json own-data/sumber/cawangan-rasmi.json
```

Skrip ini membaca waktu daripada senarai rangkaian yang sama (`rangkaian.py`). Tiada data Google.
Ia hanya membaca halaman yang dibenarkan oleh `robots.txt`. Sesetengah rangkaian tidak menerbitkan
waktu: CHAGEE, Bask Bear, Big Apple, Sushi King, Dunkin', Richiamo, FamilyMart dan Gong Cha.

Hasilnya `waktu-kedai.json` untuk dimuat dan `waktu-kedai.csv` untuk disemak dengan mata:
setiap baris menunjukkan kedai kita di sebelah cawangan rasmi yang dipadankan. Padanan yang
meragukan dan waktu yang pelik (buka kurang enam jam, atau mulai tengah hari) ditinggalkan.

Untuk memuatkannya, hantar senarai `places` kepada fungsi ini dengan akaun `service_role`
atau dalam SQL Editor. Fail baharu menggantikan waktu lama dari laman yang sama:

```sql
select public.own_data_hours_load_v1('[{"id":"src-...","hours":[...],"source":"kfc.com.my"}]');
```

Waktu berubah dari semasa ke semasa, jadi ulang langkah ini setiap beberapa bulan.

## Cadangan ikut selera

Home, senarai berdekatan dan pusingan (spin) dalam aplikasi dengan peta data sendiri membaca kedai
terus dari Supabase melalui `own_data_taste_v1`, dan **telefon** yang menyusunnya. Tiada Firebase
Function dan tiada data Google.

1. **Tag kedai.** Setiap kedai mendapat tag daripada nama, jenis dan kata carian, contohnya `thai`,
   `spicy`, `soupy`, `cheap`, `has_nuts`, `nonhalal`. Senarainya dalam migrasi
   `20270103100000_own_data_taste.sql`. Tag dikira sendiri apabila kedai dimuat atau diubah.
2. **Bacaan.** Aplikasi menghantar lokasi yang dibundarkan (lebih kurang 100 m), jarak, waktu makan dan jenis
   makanan yang dicari. Alahan, tetapan halal, kad yang dileret dan akaun **tidak** dihantar.
3. **Tapisan.** Kedai yang bercanggah dengan alahan, halal, diet, "elakkan" atau yang diketahui
   tutup tidak keluar langsung.
4. **Susunan.** Masakan kegemaran, mood, tahap pedas, bajet, waktu, jarak dan apa yang dipelajari.
   Sekali-sekala satu kad lain daripada biasa keluar supaya pilihan tidak asyik sama.

| Leret | Kesan |
| --- | --- |
| Kiri (tak nak) | Kad seterusnya keluar terus. Jenis itu turun sedikit. "Kenapa?" menerima sebab. |
| Kanan (minat) | Profil kedai dibuka. Jenis itu naik. |
| **Jom makan sini** | Direkod dalam sejarah makan. Kesan paling kuat. |

Kedai yang sudah ditunjuk berehat 26 jam. Satu spin membawa sehingga 15 kad, dan leretan tidak
menggunakan had spin harian. Apa yang dipelajari disimpan dalam telefon sahaja; ia boleh dilihat dan
dipadam di **Profil → Memori Makanan**, dan hilang jika aplikasi dibuang atau telefon bertukar.

Tag datang daripada perkataan sahaja. Kedai tanpa `has_nuts` **bukan** bermaksud bebas kacang, dan kedai
tanpa `nonhalal` **bukan** bermaksud halal. Sebab itu kad sentiasa menunjukkan amaran.

## Tambah kedai

Pengguna dan runner menghantar gerai atau kedai yang belum ada, dan anda meluluskannya sebelum
ia dipaparkan. Butangnya ada di peta, di skrin **Sarapan**, **Tengah hari** dan **Tengah malam**, dan dalam **Profil** (perlu log masuk).
Pengguna menggerakkan peta hingga pin tepat, kemudian mengisi nama dan jenis kedai. Alamat dan
waktu tidak wajib.

**Siapa yang meluluskan:** akaun `owner` atau `admin` yang aktif dalam `admin_profiles`. Log masuk ke
aplikasi dengan **e-mel yang sama** seperti Control Center, dan e-mel itu mesti sudah disahkan (log masuk
Google memang begitu). Di skrin **Tambah kedai** akan muncul baris "kedai menunggu kelulusan anda".

- **Luluskan**: kedai terus dipaparkan, dilabel "Belum disahkan". Waktu yang dihantar bersamanya
  turut diterima sebagai waktu yang ditetapkan admin.
- **Tolak** dengan sebab: sudah ada, tidak dijumpai, atau maklumat salah. Penghantar nampak sebabnya.
- **Buat asal** mengembalikan kedai ke senarai menunggu.
- Kedai yang dihantar oleh admin sendiri terus dipaparkan.
- Kedai dengan nama sama dalam jarak 300 m dianggap sudah ada. Satu orang paling banyak 60 kedai
  sehari, dan akaun yang digantung tidak boleh menghantar.

Kiriman ada dalam `own_data_private.shop_submissions` (tidak boleh dibaca umum; akaun disimpan
sebagai cincangan). Kedai yang lulus masuk ke `own_data_source_places` dengan ID `src-<ID kiriman>`,
set data `pengguna` dan lesen `User-Submission`. Muatan data terbuka yang kemudian tidak akan
menambah salinan kedua kedai itu.

Untuk memasangnya pada projek lain: jalankan migrasi `20261231100000_own_data_add_shop.sql`,
kemudian pasang fungsi Supabase `tambah-kedai` dengan `verify_jwt` dimatikan, kerana ia menyemak
log masuk sendiri.

## Peta Terokai

Migrasi `20270105100000_own_data_map.sql` memberi satu fungsi, `own_data_map_v1`. Untuk bahagian peta yang sedang
dilihat ia memulangkan jumlah sebenar kedai, tanda bagi semua kedai itu, dan 30 kedai terdekat (muka surat
seterusnya melalui `p_offset`). Jika lebih 400 kedai, tandanya ialah petak bernombor; jumlah semua tanda
sentiasa sama dengan jumlah kedai, dan aplikasi menolak jawapan yang tidak sepadan.

Aplikasi bertanya semula sendiri setiap kali peta, penapis atau carian berubah, jadi kedai yang baru diterbitkan
atau disembunyikan muncul pada gerakan peta seterusnya. Penapis **Halal disahkan** dan harga hanya muncul
selepas sekurang-kurangnya satu kedai disemak dan diterbitkan, kerana kedai sumber terbuka tiada maklumat itu.

## Kedai saya

Kedai yang disimpan, "Pernah pergi", pautan yang ditampal dan syor ("Pernah makan di sini?") kini
dalam Supabase, bukan Firestore. Semua kedai pada peta boleh disyorkan, termasuk yang belum disahkan.

- Rekod hanya boleh dibaca oleh pemiliknya. Orang lain hanya nampak **jumlah** syor sesebuah kedai.
- Paling banyak 500 kedai dan 200 pautan seorang. Akaun yang digantung tidak boleh menambah apa-apa.
- Kedai yang keluar dari peta kekal dalam senarai dengan nama asalnya, bertanda "Kedai ini tidak lagi tersedia".
- Apabila kedai sumber diterbitkan dari Control Center, syornya turut dibawa.
- "Padam akaun" dalam Tetapan membuang semua rekod itu serta-merta, bersama waktu kedai yang pernah
  dihantar dan kiriman kedai yang belum lulus. Kedai yang sudah lulus kekal, tanpa kaitan dengan sesiapa.

Data ada dalam `own_data_private.my_shops`, `my_links` dan `shop_vouches` (tidak boleh dibaca umum;
akaun disimpan sebagai cincangan). Untuk memasangnya pada projek lain: jalankan migrasi
`20270104100000_own_data_my_shops.sql`, kemudian pasang fungsi Supabase `kedai-saya` dengan
`verify_jwt` dimatikan.

## Status halal

MakanMana **tidak pernah meneka** halal daripada nama kedai atau jenis makanan. Setiap status membawa sumbernya:

| Yang dipaparkan | Sumber |
|---|---|
| Halal disahkan | Pentadbir melihat sendiri sijilnya |
| Ada sijil halal JAKIM | Senarai yang disusun daripada Direktori Halal JAKIM, dipadankan mengikut nama, lot dan poskod, dengan tarikh tamat dan tarikh semakan |
| Sijil halal dilihat di kedai | Tiga pengguna memberi jawapan yang sama |
| Kata kedai: halal | Laman rasmi syarikat, atau halaman/nama kedai itu sendiri. Bukan sijil bagi cawangan itu |
| Dikatakan halal | OpenStreetMap |
| Milik Muslim, tiada babi, tidak halal | Tiga jawapan yang sama, pentadbir, atau OpenStreetMap (tidak halal sahaja) |

- Sijil JAKIM diberi kepada premis, bukan jenama. Jadi kenyataan sesebuah rangkaian dilabel sebagai pengakuan, dan
  halaman kedai menyediakan pautan ke portal Halal Malaysia. Jangan salin data portal itu secara automatik.
- Sijil JAKIM hilang sendiri selepas tarikh tamatnya, dan jawapan pengguna tidak mengubahnya. Jika sekurang-kurangnya
  tiga pengguna berkata "tidak halal" (dan tidak kurang daripada yang berkata halal), sijil itu disenyapkan sehingga disemak.
- Jawapan pentadbir terus dipaparkan. Dua jawapan "tidak halal" membuang sesuatu pengakuan. Sumber yang bercanggah
  dibiarkan sebagai tidak diketahui.
- Cip **Halal** pada peta memilih kedai bersijil, yang mengaku halal dan milik Muslim, dan aplikasi mengatakannya.
- Senarai lama masih menerima `halal_status = unknown` bagi pengakuan, jadi versi app yang lama tidak memaparkannya
  sebagai sijil.
- "Padam akaun" turut membuang jawapan halal seseorang.

Data dimuat dengan `own_data_halal_load_v1(admin, origin, rows)`; setiap muatan menggantikan muatan lama bagi sumber
yang sama. Rangkaian yang diketahui bukan pemegang sijil tidak dimasukkan.

## Alamat anggaran

Kedai yang tiada alamat dalam data asalnya mendapat "Berhampiran <jalan>, <kawasan>" daripada jalan bernama yang
terdekat (dalam 100 m) dalam OpenStreetMap, atau kawasan sahaja jika tiada. Diuji dengan kedai yang alamatnya
diketahui: jalan terdekat ialah jalan sebenar bagi 54% kedai, sebab itu ayatnya "Berhampiran". Pandu arah tetap
menggunakan koordinat. Lajur `address_from` menyimpan asalnya, dan alamat sebenar dalam muatan kemudian menggantikannya.

`own-data/sources/alamat_dekat.py` membuat senarainya daripada fail OpenStreetMap; muatkan hasilnya dengan
`own_data_address_load_v1(admin, rows)`. Alamat sebenar tidak pernah ditulis ganti.

## Lengkapkan kedai berdekatan

Skrin **Tambah kedai** membuka senarai 20 kedai terdekat (1.5 km) yang belum ada status halal atau waktu. Ini cara
paling cepat melengkapkan kawasan sendiri: jawapan pentadbir terus dipaparkan, jadi seorang pentadbir boleh berjalan
di satu deretan kedai dan mengisinya semua. Jawapan orang lain menunggu persetujuan (tiga bagi halal, dua bagi waktu).

Semua ini perlukan migrasi `20270109100000_own_data_halal.sql` dan fungsi `kedai-saya` dipasang semula.
Dari 0.4.0, borang waktu juga dihantar melalui `kedai-saya`; `waktu-kedai` kekal untuk versi lama.

## Ulasan kedai

Setiap kedai pada peta boleh diulas dalam app: 1 hingga 5 bintang dan ayat pilihan sehingga 500 huruf. Semuanya
disimpan dalam Supabase sendiri (`own_data_private.shop_reviews`), bukan Firestore.

- **Di kedai:** tekan "Check-in & tulis ulasan" dalam 500 m dari kedai, tunggu 5 minit, kemudian tulis. Jarak
  dikira oleh pelayan. Lokasi telefon tidak disimpan. Check-in luput selepas 12 jam.
- **Delivery:** tidak perlu check-in, tetapi menunggu kelulusan pentadbir.
- **Daripada rekod makan:** terus dipaparkan.
- Satu ulasan bagi setiap orang dan kedai, paling banyak 5 ulasan baharu sehari. Mengubah ulasan tidak dikira baharu.
- Tiga laporan daripada orang berlainan menyorokkan ulasan sehingga disemak. Selepas diluluskan, laporan tidak
  menyorokkannya lagi melainkan ayatnya diubah.
- Pentadbir menyemak di **Tambah kedai** (kad "ulasan menunggu semakan"). Pentadbir ialah orang yang sama seperti
  untuk kedai baharu.
- "Padam akaun" turut memadam ulasan, check-in dan laporan. Apabila kedai data terbuka disahkan, ulasannya
  berpindah ke kedai yang disahkan itu.

Untuk memasangnya: jalankan migrasi `20270108100000_own_data_reviews.sql`, kemudian pasang semula fungsi
`kedai-saya`. Ulasan lama dalam Firestore tidak dipindahkan.

## Badge

Dua belas badge, setiap satu dengan tiga peringkat: **Pemula**, **Pertengahan** dan **Legend**. KPI
(berapa kali perlu dibuat):

| Badge | Yang dikira | Pemula | Pertengahan | Legend | Dikira oleh |
|---|---|---|---|---|---|
| Kaki Makan | kedai berlainan yang pernah dikunjungi | 5 | 25 | 100 | telefon dan pelayan, ikut yang lebih besar |
| Kelawar Makan | malam dengan check-in, 12 tengah malam hingga 5 pagi | 1 | 5 | 20 | telefon |
| Ayam Berkokok | pagi dengan check-in, 5 hingga 9 pagi | 1 | 10 | 30 | telefon |
| Tunai Janji | kedai yang disimpan, kemudian dikunjungi | 1 | 10 | 30 | pelayan |
| Penjejak Gerai | kedai baharu yang ditambah dan lulus | 1 | 5 | 20 | pelayan |
| Lidah Jujur | ulasan dan syor kedai | 3 | 15 | 50 | pelayan, dan telefon untuk ulasan lama |
| Kamera Dulu | siaran bergambar | 3 | 15 | 50 | telefon |
| Kata Orang Sedap | suka daripada orang lain | 10 | 50 | 200 | telefon |
| Rajin Sembang | siaran orang lain yang dikomen | 10 | 50 | 200 | telefon |
| Adil Tong-Tong | bil Tong-Tong yang selesai | 1 | 5 | 15 | telefon |
| Ikut Takdir | leretan ke kanan selepas spin | 5 | 25 | 100 | telefon |
| Jimat Bijak | hari yang direkod belanjanya | 7 | 30 | 100 | telefon |

Badge khas **Sifu Seribu Rasa** berada di luar tiga kategori itu dan ada satu KPI sahaja: **1,000 ulasan**
yang dipaparkan. Pelayan sendiri mengiranya daripada `shop_reviews`, jadi telefon tidak boleh mendakwanya. Dengan
had 5 ulasan baharu sehari, badge ini mengambil sekurang-kurangnya 200 hari. Syor dan ulasan lama tidak dikira.

Untuk menukar KPI, tukar `own_data_private.badge_goals` melalui migrasi baharu dan `kBadgeGoals` dalam
`lib/features/badges/badge_catalog.dart`; ujian memastikan kedua-duanya sama.

- Kiraan tidak pernah turun dan badge yang dicapai tidak ditarik balik. Suka dan komen sendiri tidak dikira.
- Badge peribadi: orang lain hanya nampak hingga tiga badge yang dipilih sendiri, atau yang dikongsi ke dinding.
- Kiraan daripada siaran, bil dan belanja dilaporkan oleh telefon, jadi jangan beri ganjaran wang
  atau baucar berdasarkan badge.
- "Padam akaun" turut membuang semua badge.

Untuk memasangnya: jalankan migrasi `20270106100000_own_data_badges.sql` dan
`20270107100000_own_data_special_badge.sql`, kemudian pasang semula fungsi `kedai-saya`. Versi app yang lama tetap berfungsi dengan fungsi baharu itu.

## Ujian

```bash
node --test own-data/test/semak-kedai.test.mjs own-data/test/waktu-kedai.test.mjs \
  own-data/test/tambah-kedai.test.mjs own-data/test/kedai-saya.test.mjs
python3 own-data/test/ambil_waktu_test.py
python3 own-data/test/ambil_cawangan_test.py   # perlu pyarrow, numpy dan scipy
python3 own-data/test/gerai_test.py
python3 own-data/test/ambil_senarai_test.py  # perlu pyarrow, numpy dan scipy
python3 own-data/test/ambil_rekod_test.py    # perlu pyarrow, numpy dan scipy
python3 own-data/test/alamat_dekat_test.py   # perlu shapely
```

`place_import_and_search.sql`, `open_sources.sql`, `official_branches.sql`, `nearby.sql`,
`hours.sql`, `midnight.sql`, `meals.sql`, `taste.sql`, `map.sql`, `add_shop.sql`, `my_shops.sql`, `badges.sql`,
`reviews.sql` dan `halal.sql` dalam `own-data/test/` menguji pangkalan data. Jalankan hanya pada pangkalan tempatan yang boleh dibuang.

## Terbitkan aplikasi dengan peta dihidupkan

Peta ini mati melainkan tetapannya diberi semasa membina aplikasi. Ikut bahagian
"Keluaran dengan peta data sendiri" dalam `scripts/release_provenance/README.md`.
Kedai sumber bagi Selangor, Negeri Sembilan, Terengganu dan Kelantan sudah dimuat dan ditunjukkan
dalam pangkalan data sebenar sejak 26 Disember 2026 (83,500 kedai dipapar, migrasi hingga `20270105100000` dipasang).
Di negeri lain hanya cawangan ZUS dan McDonald's serta kedai dalam senarai pemilik (mamak, tomyam, makan tengah hari,
sarapan dan warung) yang ada buat masa ini, kira-kira 17,300 kedai. Jadi di sana kafe, burger dan kedai minuman masih sedikit.

"Pilih kawasan" menyenaraikan 213 pekan di 15 negeri dan wilayah. Labuan dan pekan kecil yang belum ada 30 kedai dalam 5 km
tidak disenaraikan. Selepas memuat lebih banyak kedai, jalankan `own-data/sources/titik_pekan.sql` (baca sahaja) dan salin
barisnya ke `lib/features/explore/own_data/own_data_areas.dart`.

Selain peta, aplikasi itu juga membaca kedai untuk Home, cadangan dan pusingan terus dari
Supabase, jadi migrasi `20270103100000` mesti dipasang dahulu. Hanya carian kedai semasa check-in
masih melalui fungsi pelayan; lihat `docs/KELUARAN_PETA_DATA_SENDIRI.md`.
