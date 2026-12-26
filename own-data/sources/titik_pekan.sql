-- Titik pekan bagi "Pilih kawasan" di luar Selangor, Negeri Sembilan, Terengganu dan Kelantan.
-- Baca sahaja. Jalankan semula selepas memuat lebih banyak kedai, kemudian salin barisnya ke
-- lib/features/explore/own_data/own_data_areas.dart.
--
-- Alamat di negeri ini tidak ditulis seragam, jadi pekan dikenali daripada namanya dalam alamat.
-- Titiknya ialah titik tengah kedai yang menyebut pekan itu, tanpa yang jauh. Pekan disenaraikan
-- jika sekurang-kurangnya 4 kedai menyebutnya di situ dan ada 30 kedai atau lebih dalam 5 km.
with names(state,list) as (values
('Kuala Lumpur','KLCC;Bukit Bintang;Chow Kit;Kampung Baru=kampung baru|kampong baru|kg baru;Pudu;Brickfields;Bangsar;Mid Valley;Cheras (KL)=cheras;Bandar Tun Razak;Setapak;Wangsa Maju;Sentul;Kepong;Jinjang;Segambut;Mont Kiara=mont kiara|mon''t kiara|montkiara;Sri Hartamas;TTDI=ttdi|taman tun dr ismail|taman tun;Damansara Heights=damansara heights|bukit damansara;Bukit Jalil;Sri Petaling=sri petaling|seri petaling;Sungai Besi;Jalan Klang Lama=klang lama|old klang road;Kuchai Lama;Pantai Dalam;Jalan Ipoh;OUG;Taman Desa'),
('Putrajaya','Putrajaya'),
('Melaka','Bandar Melaka=bandaraya melaka|bandar melaka|melaka raya|jonker|hang tuah|bunga raya;Ayer Keroh=ayer keroh|air keroh;Alor Gajah;Jasin;Masjid Tanah;Merlimau;Batu Berendam;Bukit Baru;Klebang;Cheng;Durian Tunggal;Sungai Udang;Bukit Katil;Tanjung Kling=tanjung kling|tanjong kling|tanjung keling;Krubong'),
('Johor','Johor Bahru;Skudai;Tebrau;Masai;Pasir Gudang;Iskandar Puteri=iskandar puteri|nusajaya;Gelang Patah;Kulai;Senai;Ulu Tiram;Kota Tinggi;Pontian;Batu Pahat;Parit Raja;Yong Peng;Kluang;Simpang Renggam;Ayer Hitam=ayer hitam|air hitam;Muar;Pagoh;Tangkak;Segamat;Labis;Mersing;Pengerang;Bandar Penawar;Johor Jaya;Larkin;Permas Jaya;Bukit Indah;Mount Austin=mount austin|austin heights'),
('Pahang','Kuantan;Indera Mahkota;Balok;Temerloh=temerloh|temerluh;Mentakab;Bentong;Raub;Jerantut;Kuala Lipis;Pekan;Cameron Highlands=tanah rata|brinchang|cameron highlands;Genting Highlands;Maran;Rompin;Gambang;Triang;Karak;Cherating;Chenor'),
('Perak','Ipoh;Menglembu;Tambun;Taiping;Kamunting;Sitiawan / Seri Manjung=sitiawan|seri manjung|sri manjung;Lumut;Pangkor;Teluk Intan;Kampar;Kuala Kangsar;Batu Gajah;Tapah;Bidor;Tanjung Malim=tanjung malim|tanjong malim;Slim River;Parit Buntar;Bagan Serai;Gerik=gerik|grik;Lenggong;Sungai Siput;Chemor;Seri Iskandar / Bota=seri iskandar|sri iskandar|bota;Gopeng;Ayer Tawar;Hutan Melintang;Pantai Remis'),
('Pulau Pinang','George Town=george town|georgetown;Jelutong;Gelugor;Bayan Baru / Bayan Lepas=bayan baru|bayan lepas;Air Itam=ayer itam|air itam;Tanjung Tokong=tanjung tokong|tanjong tokong;Tanjung Bungah=tanjung bungah|tanjong bungah;Batu Ferringhi=batu ferringhi|batu feringghi;Balik Pulau;Teluk Kumbar=teluk kumbar|telok kumbar;Butterworth;Seberang Jaya;Perai=prai|perai;Bukit Mertajam;Permatang Pauh;Kepala Batas;Simpang Ampat;Nibong Tebal;Sungai Bakap;Batu Kawan;Tasek Gelugor;Penaga'),
('Kedah','Alor Setar=alor setar|alor star;Sungai Petani;Kulim;Jitra;Kuah (Langkawi)=kuah;Pantai Cenang (Langkawi)=cenang|chenang;Baling;Yan;Gurun;Pendang;Changlun=changlun|changloon;Sik;Bedong;Padang Serai;Lunas;Kuala Ketil;Kuala Kedah;Pokok Sena;Kuala Nerang;Guar Chempedak'),
('Perlis','Kangar;Arau;Kuala Perlis;Padang Besar;Beseri'),
('Sabah','Kota Kinabalu;Penampang;Inanam;Putatan;Papar;Tuaran;Sandakan;Tawau;Lahad Datu;Semporna;Keningau;Kudat;Ranau;Kundasang;Beaufort;Kota Belud'),
('Sarawak','Kuching;Kota Samarahan=samarahan;Serian;Sri Aman;Sibu;Bintulu;Miri;Limbang;Sarikei;Lawas;Mukah'),
('Labuan','Labuan')
), town as materialized (
  select state,split_part(x,'=',1) as name,'\m('||coalesce(nullif(split_part(x,'=',2),''),lower(split_part(x,'=',1)))||')\M' as words
    from names,unnest(string_to_array(list,';')) x
), shop as materialized (
  select state,lower(coalesce(address,'')||' , '||coalesce(area,'')) as txt,latitude as la,longitude as lo from public.own_data_source_places where status='visible'
), said as materialized (
  select t.state,t.name,s.la,s.lo from town t join shop s on s.state=t.state and s.txt ~ t.words
), first as (
  select state,name,count(*) as n,percentile_cont(0.5) within group (order by la) as la,percentile_cont(0.5) within group (order by lo) as lo from said group by 1,2
), point as materialized (
  select s.state,s.name,f.n,count(*) as here,percentile_cont(0.5) within group (order by s.la) as la,percentile_cont(0.5) within group (order by s.lo) as lo
    from said s join first f using (state,name) where abs(s.la-f.la)<0.036 and abs(s.lo-f.lo)<0.036 group by 1,2,3
), counted as (
  select p.*,(select count(*) from shop s where s.la between p.la-0.045 and p.la+0.045 and s.lo between p.lo-0.046 and p.lo+0.046
      and 12742*asin(sqrt(power(sin(radians(s.la-p.la)/2),2)+cos(radians(p.la))*cos(radians(s.la))*power(sin(radians(s.lo-p.lo)/2),2)))<=5) as near from point p
)
select state,near>=30 and here>=4 as listed,here,near,format('    (''%s'', %s, %s),',name,to_char(la,'FM990.000'),to_char(lo,'FM990.000')) as dart
  from counted order by array_position(array['Kuala Lumpur','Putrajaya','Melaka','Johor','Pahang','Perak','Pulau Pinang','Kedah','Perlis','Sabah','Sarawak','Labuan'],state),n desc,name;
