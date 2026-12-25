---
title: Privacy Policy
permalink: /privacy/
---

# Privacy Policy

**Last updated: December 25, 2026**

AuraTune ("we", "our", or "the app") is built and maintained by Erdinç Yılmaz. This Privacy Policy explains what data the app collects, how it is used, and the choices you have. By using AuraTune you agree to this policy.

---

## 1. Information We Collect

AuraTune only collects the minimum information needed to deliver its core functionality:

- **Profile data you provide**: name, preferred wake-up time, favorite music genres, and selected music platform (Spotify, Apple Music, or YouTube Music).
- **Account data**: the email address you register with, used only to sign you in. If you continue with Apple or Google, we receive your name and email address from them (with Apple you can hide your email). We never see your Apple or Google password.
- **Friends**: your username, name and profile emoji, who you follow each other with, whom you blocked, and what you send to friends (water reminders and songs).
- **What friends see**: today's number of glasses and your goal, and your last 50 liked songs. Only people you accepted see them, and each can be turned off in Profile. Medicine reminders are never shared.
- **Notification address**: a device token, so a friend's reminder can reach you.
- **Reminder data**: your water and medicine reminders, stored with your account so they follow you to another device.
- **Locally stored preferences**: app language and notification settings, stored on your device.
- **Operational data sent to AI**: your selected genres and the current local time are sent to Google Gemini in order to generate a daily song suggestion. No personally identifying information (name, email, location, contacts, advertising identifier, etc.) is sent.

We do **not** collect:
- Phone numbers or contacts
- Location data
- Advertising identifiers
- Browsing history or usage analytics
- Photos, microphone, or camera input

---

## 2. How We Use Your Information

The information collected is used solely to:

- Generate a personalized daily song recommendation
- Schedule your morning notification at your chosen time
- Open the recommended song in your preferred music app
- Remember your preferences between sessions

We do **not** use your information for advertising, profiling, or behavioral tracking.

---

## 3. Data Storage

- Profile data (name, wake-up time, genres, platform) is stored in our backend provider, **Firebase Firestore**, in a secure database. Data is associated with your anonymous user identifier only.
- Local preferences are stored on your device using Apple's secure storage APIs (UserDefaults).
- Your own reminders and the morning song are scheduled on-device by iOS. Notifications from friends pass through our small delivery server (Cloudflare) and Firebase Cloud Messaging. That server stores only your user identifier, device token, app language and, for two days, which notifications were already delivered.
- What friends send you is removed after seven days, the next time you open the app.

---

## 4. Third-Party Services

AuraTune uses the following third-party services. Each has its own privacy policy:

- **Google Gemini API** — receives anonymized prompts (genres + time) to generate song suggestions. [Google Privacy Policy](https://policies.google.com/privacy)
- **Sign in with Apple and Google Sign-In** — used only if you choose them to sign in.
- **Firebase** — signs you in and stores your profile data securely. [Firebase Privacy Policy](https://firebase.google.com/support/privacy)
- **Cloudflare** — runs the server that delivers friends' notifications. [Cloudflare Privacy Policy](https://www.cloudflare.com/privacypolicy/)
- **Apple Push / Local Notifications** — used to deliver your morning notification. Governed by Apple's privacy policy.

When you tap a notification, AuraTune attempts to open Spotify, Apple Music, or YouTube Music using the system URL scheme. AuraTune does not share data with these apps beyond the song title and artist needed to perform the search.

---

## 5. Data Sharing

We do **not** sell, rent, or share your personal data with any third party for marketing purposes. Data is shared only with the service providers listed above and only to the extent necessary to deliver app functionality.

---

## 6. Children's Privacy

AuraTune is not directed to children under 13. We do not knowingly collect personal information from children. If you believe a child has provided us with personal information, please contact us so we can delete it.

---

## 7. Your Rights

You can at any time:

- Edit your profile data, stop sharing, remove or block a friend, or delete your account with all its data inside the app
- Disable notifications in iOS Settings → AuraTune
- Delete the app to remove all locally stored data
- Contact us to request deletion of any data stored in our backend

To request deletion of remote data, email us using the address in the Support section.

---

## 8. Security

We use industry-standard practices (HTTPS for all network calls, secure backend storage, no third-party tracking SDKs) to protect your data. No method of transmission over the Internet is 100% secure, but we take reasonable measures to protect your information.

---

## 9. Changes to This Policy

We may update this Privacy Policy from time to time. The "Last updated" date at the top will reflect any changes. Continued use of AuraTune after changes constitutes acceptance of the updated policy.

---

## 10. Contact

For privacy-related questions or data deletion requests, please open an issue on our [GitHub repository](https://github.com/erdncyz/AuraTune/issues) or email us at the address listed on the [Support page](support).

---

# Gizlilik Politikası (Türkçe)

**Son güncelleme: 25 Aralık 2026**

AuraTune, Erdinç Yılmaz tarafından geliştirilmiş ve sürdürülmektedir. Bu Gizlilik Politikası, uygulamanın hangi verileri topladığını, bunları nasıl kullandığını ve sahip olduğun seçimleri açıklar. AuraTune'u kullanarak bu politikayı kabul etmiş olursun.

## 1. Topladığımız Bilgiler

- **Senin sağladığın profil bilgileri**: isim, uyanma saati, favori müzik türleri, seçtiğin müzik platformu.
- **Hesap bilgisi**: kayıt olduğun e-posta adresi; yalnızca giriş için kullanılır. Apple veya Google ile devam edersen adını ve e-posta adresini onlardan alırız (Apple'da e-postanı gizleyebilirsin). Apple veya Google şifreni hiçbir zaman görmeyiz.
- **Arkadaşlar**: kullanıcı adın ve ismin, kimlerle takipleştiğin, kimi engellediğin ve arkadaşlarına gönderdiklerin (su hatırlatması ve şarkı).
- **Arkadaşlarının gördükleri**: bugün içtiğin bardak sayısı, hedefin ve son 50 beğendiğin şarkı. Yalnızca kabul ettiğin kişiler görür; ikisini de Profil'den ayrı ayrı kapatabilirsin. İlaç hatırlatıcıların hiçbir zaman paylaşılmaz.
- **Bildirim adresi**: arkadaşının hatırlatması sana ulaşsın diye cihazının bildirim kimliği.
- **Hatırlatıcılar**: su ve ilaç hatırlatıcıların, başka cihazına da gelsin diye hesabınla saklanır.
- **Cihazda saklanan tercihler**: uygulama dili, bildirim ayarları.
- **Yapay zekâya gönderilen veriler**: sadece seçtiğin türler ve yerel saat Google Gemini'ye gönderilir. Hiçbir kişisel tanımlayıcı (isim, e-posta, konum vb.) gönderilmez.

Şunları **toplamayız**: telefon, konum, reklam kimliği, kullanım analitiği, fotoğraf, mikrofon, kamera verisi.

## 2. Verileri Nasıl Kullanırız

- Sana özel günlük şarkı önerisi oluşturmak
- Belirlediğin saatte sabah bildirimini planlamak
- Önerilen şarkıyı tercih ettiğin müzik uygulamasında açmak
- Tercihlerini hatırlamak

Verilerini **reklamcılık veya profilleme için kullanmıyoruz**.

## 3. Veri Saklama

- Profil verileri güvenli veritabanı sağlayıcımız **Firebase Firestore**'da, anonim kullanıcı kimliğine bağlı olarak saklanır.
- Yerel tercihler Apple'ın güvenli API'leriyle (UserDefaults) cihazında saklanır.
- Kendi hatırlatıcıların ve sabah şarkın cihazında planlanır. Arkadaşlarından gelen bildirimler küçük bir iletim sunucusundan (Cloudflare) ve Firebase Cloud Messaging'den geçer. Bu sunucu yalnızca kullanıcı kimliğini, cihazının bildirim kimliğini, uygulama dilini ve iki gün boyunca hangi bildirimin iletildiğini saklar.
- Arkadaşlarının gönderdikleri yedi gün sonra, uygulamayı ilk açtığında silinir.

## 4. Üçüncü Taraf Servisler

- **Google Gemini API** — anonim istekler (türler + saat) gönderilir.
- **Apple ile Giriş ve Google ile Giriş** — yalnızca giriş için bunları seçersen kullanılır.
- **Firebase** — girişini yapar ve profil verisini saklar.
- **Cloudflare** — arkadaş bildirimlerini ileten sunucuyu çalıştırır.
- **Apple Bildirim Sistemi** — sabah bildirimini iletir.

## 5. Veri Paylaşımı

Verilerini hiçbir üçüncü tarafa pazarlama amacıyla satmaz, kiralamaz veya paylaşmayız.

## 6. Çocukların Gizliliği

AuraTune 13 yaş altı çocuklara yönelik değildir. Bilerek çocuklardan veri toplamayız.

## 7. Haklarınız

Her an profil verilerini uygulama içindeki Ayarlar ekranından düzenleyebilir veya silebilir, bildirimleri iOS Ayarları üzerinden kapatabilir, uygulamayı silerek tüm yerel veriyi kaldırabilirsin. Hesabını tüm verisiyle birlikte uygulamadan silebilirsin: Profil → Hesabı sil.

## 8. Güvenlik

Tüm ağ çağrılarında HTTPS kullanırız, üçüncü taraf takip SDK'sı içermez. Mutlak güvenlik garanti edilemese de makul önlemleri alırız.

## 9. Değişiklikler

Bu politika zaman zaman güncellenebilir. "Son güncelleme" tarihi değişiklikleri yansıtır.

## 10. İletişim

Gizlilikle ilgili sorular için [GitHub sayfamız](https://github.com/erdncyz/AuraTune/issues) üzerinden ulaşabilirsin.
