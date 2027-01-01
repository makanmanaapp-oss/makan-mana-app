# Pembaca gambar makanan (flutter_onnxruntime): kod natif memanggil kelas ini
# mengikut nama, jadi R8 tidak boleh menamakan semula atau membuangnya.
-keep class ai.onnxruntime.** { *; }
