# Grammaire Active (A1–B2) — Multi-Level iOS Learning App

Ứng dụng iOS học ngữ pháp tiếng Pháp **xuyên suốt 4 cấp độ CEFR A1 → A2 → B1 → B2**, thiết kế theo kiến trúc **Level Packs** (mở rộng A2, B1, B2 bằng JSON mà không cần sửa code Swift) và **Điều hướng thông minh 4 trục** (Smart Resume, Level Switcher, Xoắn ốc Chủ điểm A1→B2, Global Search).

## Tài liệu thiết kế & Lộ trình
- [`TODO.md`](TODO.md): Danh sách công việc cần làm sau MVP (7 Phases: OCR pipeline, hoàn thiện 34 bài A1, Bilan, Exercise Widgets nâng cao, AI Tutor/Shadowing, mở rộng A2–B2).
- [`docs/MULTILEVEL_ARCHITECTURE_A1_B2.md`](docs/MULTILEVEL_ARCHITECTURE_A1_B2.md): Kiến trúc đa cấp độ A1–B2, bản đồ Xoắn ốc Ngữ pháp (Grammar Spiral) & quy trình nạp sách A2/B1/B2.
- [`docs/EXERCISE_TAXONOMY_AND_SCHEMA.md`](docs/EXERCISE_TAXONOMY_AND_SCHEMA.md): Phân loại dạng bài tập & thiết kế Schema/Database.
- [`docs/IOS_APP_SPEC_AND_WIREFRAMES.md`](docs/IOS_APP_SPEC_AND_WIREFRAMES.md): Spec & Wireframes giao diện iOS.

## Cấu trúc dữ liệu đa cấp (`data/`)
- [`data/catalog.json`](data/catalog.json): Manifest tổng hợp 4 cấp độ A1–B2 + 8 trục chủ điểm xuyên cấp.
- [`data/levels/a1/`](data/levels/a1/): Trọn mục lục 34 Unités A1 + 21 tiêu chí Auto-évaluation + `units/a1_u01.json`, `units/a1_u02.json`.
- [`data/levels/a2/`](data/levels/a2/), [`b1/`](data/levels/b1/), [`b2/`](data/levels/b2/): Khung sẵn Level Pack đã nối sẵn liên kết xoắn ốc về A1 — sẵn sàng thả file `units/*.json` mới.

## Kiểm chứng & Chạy ứng dụng

```bash
# 1. Đồng bộ toàn bộ Level Packs vào iOS App Bundle
./scripts/sync_resources.sh

# 2. Biên dịch GrammaireCore & kiểm chứng toàn bộ JSON + Đồ thị Xoắn ốc A1–B2
cd ios && swift run GrammaireValidator
```

Mở `ios/GrammaireActive/GrammaireActive.xcodeproj` bằng **Xcode 16+** và nhấn `⌘R` trên iPhone Simulator (iOS 17+).
