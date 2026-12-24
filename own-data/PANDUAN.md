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

Pangkalan data Control Center perlu mempunyai tiga migrasi dalam
`supabase/migrations/`, mengikut urutan nama fail. Cuba pada pangkalan ujian dahulu.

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

Butang ini berada pada cawangan `feature/own-data-map-publish` dalam repo Control
Center dan belum dipasang. Ia dimatikan sehingga `OWN_DATA_MAP_PUBLISH_ENABLED=true`
ditetapkan pada pelayan.

## Ujian

```bash
node --test own-data/test/semak-kedai.test.mjs
```

`own-data/test/place_import_and_search.sql` menguji pangkalan data. Jalankan hanya
pada pangkalan tempatan yang boleh dibuang.
