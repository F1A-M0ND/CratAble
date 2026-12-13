# QA บนเว็บ GitHub Pages — 13 ธันวาคม 2569 (2026-12-13)

URL: https://wkmm2.github.io/cratable/ · รุ่นเว็บ build จากโค้ด commit `2ea1889` (การ์ด 150×210)

## ผล

| ชุด | ผล |
|---|---|
| Godot local 14 ชุด + card_size_consistency | ผ่านครบ (เช่น regression 13/13, card_zone 100/100, text_cards 46/46) |
| `tests/run_online.ps1` สองโปรเซสผ่าน Supabase Realtime จริง | `ONLINE_RESULT 47/47` |
| Host/Guest บนเว็บจริง (Chrome 158 Host + Edge 158 Guest, headless, 1280×720) | 17/17 จุดตรวจผ่าน |

จุดตรวจบนเว็บจริง: สมัครบัญชีชื่อผู้ใช้ 2 บัญชี · Host สร้างห้อง · Guest เข้าห้อง ·
Guest เลือก GBdeck แล้ว Host ได้รับ · Guest จั่ว · Host จั่วแล้ว Guest เห็นกองอัปเดต ·
ทอยลูกเต๋าทั้งสองทิศ · ตัวนับทั้งสองทิศ · Guest วางการ์ดจากมือลงโต๊ะแล้ว Host เห็น ·
ตัดเน็ต Guest 10 วินาทีแล้วต่อใหม่ ยังรับอัปเดตจาก Host ได้ · ออกจากห้องทั้งคู่ ·
ไม่มี Godot/browser runtime error · ห้องปิดและหายจากรายการ · revoke session บัญชี QA

โหลดหน้าแรกครั้งแรกประมาณ 6.5–13 วินาที (headless/SwiftShader ไม่ใช่ตัวแทนเครื่องจริง)

## สิ่งที่แก้ระหว่างทดสอบ

- `tests/run_online.ps1` บันทึกเป็น UTF-8 แบบมี BOM: Windows PowerShell 5.1 อ่านข้อความไทยในสคริปต์ผิด
  ทำให้จุดตรวจ `failed_lookup_preserves_pile_and_hand` ล้มทั้งที่แอปทำงานถูก
- ความล้มเหลวอื่นระหว่างรันเป็นพิกัดคลิกในสคริปต์ทดสอบ ไม่ใช่บั๊กของแอป

## ข้อจำกัด

- ทดสอบสองเบราว์เซอร์บนเครื่องเดียว ยังไม่ใช่โน้ตบุ๊กจริง 2 เครื่องต่างเครือข่าย
- บัญชี QA (QA_pages_*) ถูก revoke session แล้ว แต่การลบบัญชีออกจาก Auth ต้องใช้ Supabase Dashboard
  (ไม่มี service_role ในเครื่องนี้ และไม่ควรมี)
- การกู้รหัสผ่านทางอีเมลบนโดเมนนี้ต้องเพิ่ม `https://wkmm2.github.io/cratable/` ใน Supabase Auth Redirect URLs
