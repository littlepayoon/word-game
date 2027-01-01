# แอป Android ของเกมส่งชื่อคำ

แอปเปิดหน้าเกม https://littlepayoon.github.io/word-game/ เต็มจอ แก้ `index.html` แล้วแอปได้ของใหม่เลย ต้องอัปโหลดแอปใหม่เฉพาะตอนแก้ไฟล์ในโฟลเดอร์นี้

- ชื่อแพ็กเกจ `com.littlepayoon.wordgame` เปลี่ยนไม่ได้หลังอัปโหลดครั้งแรก
- `store/` ไอคอนและภาพสำหรับหน้าร้าน Google Play (ชื่อและคะแนนในภาพเป็นตัวอย่าง)
- กุญแจเซ็นแอปห้ามอยู่ใน repo นี้ เพราะ repo เป็นสาธารณะ

## สร้างไฟล์อัปโหลด

1. เพิ่ม `versionCode` ใน `app/build.gradle` ทีละ 1 ทุกครั้งที่อัปโหลด
2. ตั้ง `ANDROID_HOME` และ `WORDGAME_KEYSTORE_PROPERTIES` (ที่อยู่ไฟล์ `keystore.properties` ซึ่งวางไว้ข้างไฟล์กุญแจ)
3. สั่ง `./gradlew bundleRelease` ได้ไฟล์ที่ `app/build/outputs/bundle/release/app-release.aab`

ทดสอบกับหน้าเว็บในเครื่อง: รัน `python3 -m http.server 8080` ที่รากของ repo ต่อเครื่องแล้วสั่ง `adb reverse tcp:8080 tcp:8080` และ `./gradlew installDebug`
