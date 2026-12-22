# Reglas de R8 de Remi (Flutter agrega este archivo solo en release).
#
# google_mlkit_text_recognition menciona los reconocedores de otros alfabetos,
# que no se incluyen (Remi usa solo el latino, con el modelo dentro del APK).
-dontwarn com.google.mlkit.vision.text.chinese.**
-dontwarn com.google.mlkit.vision.text.devanagari.**
-dontwarn com.google.mlkit.vision.text.japanese.**
-dontwarn com.google.mlkit.vision.text.korean.**
