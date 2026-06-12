# Hata veren tüm uyarıları ve eksik sınıfları yoksay
-ignorewarnings

# ML Kit ve MediaPipe için özel istisnalar
-dontwarn javax.lang.model.**
-dontwarn autovalue.shaded.com.squareup.javapoet.**
-dontwarn com.google.auto.value.**
-dontwarn javax.annotation.**
-dontwarn javax.lang.model.element.**
-dontwarn javax.lang.model.type.**
-dontwarn javax.lang.model.util.**

# Gerekli ek açıklamaları koru
-keepattributes *Annotation*