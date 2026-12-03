# aConnect+

แอปพลิเคชัน macOS แบบ Native SwiftUI สำหรับเชื่อมต่ออุปกรณ์ **Android ผ่านสาย USB (MTP)** และจัดการไฟล์แบบ **Dual-Pane (Mac ฝั่งซ้าย / Android ฝั่งขวา)**

## ความสามารถหลัก
- **เชื่อมต่อ Android ผ่าน USB MTP (`libmtp`)**: ไม่ต้องเปิด USB Debugging บนมือถือ แค่เสียบสายและเลือกโหมด *File Transfer (MTP)*
- **ตรวจจับ USB อัตโนมัติ (Hot-plug)**: ใช้ IOKit เฝ้าดูการเสียบ/ถอดสาย USB และเชื่อมต่อให้อัตโนมัติ
- **Dual-Pane Interface**: แสดงไฟล์ฝั่ง Mac (ซ้าย) และ Android (ขวา) พร้อมแถบ Quick Locations, Breadcrumbs, ค้นหา และเรียงลำดับ
- **จัดการไฟล์ครบวงจร**: Copy / Move (รองรับทั้งไฟล์และโฟลเดอร์แบบ Recursive), Delete, Rename, สร้างโฟลเดอร์ใหม่
- **Drag & Drop**: ลากไฟล์ข้ามฝั่งระหว่าง Mac ↔ Android หรือลากจาก macOS Finder มาวางที่ฝั่ง Android ได้โดยตรง
- **Progress Bar + Cancel**: แสดงความคืบหน้าแบบเรียลไทม์พร้อมปุ่มยกเลิกกลางคัน
- **ปลดล็อก USB**: มีปุ่มเคลียร์โปรเซส macOS (`ptpcamera` / `Android File Transfer Agent`) ที่อาจแย่งพอร์ต USB

## วิธีสร้างไฟล์ `aConnect+.app`
```bash
chmod +x scripts/build_app.sh
./scripts/build_app.sh
open "dist/aConnect+.app"
```
