# Phân loại Dạng Bài Tập & Thiết kế Schema (`Grammaire active A1.pdf`)

Tài liệu này tổng hợp toàn bộ hệ thống dạng bài tập được bóc tách từ sách [Grammaire active A1.pdf](../Grammaire%20active%20A1.pdf) (95 trang, 34 Unités + Bilan + Auto-évaluation + Les sons du français + Tableau des conjugaisons + Transcription du CD audio) nhằm thiết kế **JSON Content Schema** và **Database Schema (SQLite / SwiftData)** chuẩn hóa ngay từ đầu.

---

## 1. Bóc tách 13 dạng bài tập toàn sách (Exercise Taxonomy)

Bằng việc khảo sát cả phần có text layer (tr. 1–16) và các trang ảnh scan (tr. 17–95), toàn bộ bài tập trong 34 Unités + Bilan quy về **13 loại `exercise_type`** rõ ràng, mỗi loại ánh xạ 1–1 sang một SwiftUI Interactive Widget:

| # | `exercise_type` | Đề bài tiêu biểu trong sách | Ví dụ thực tế trong PDF | Cách chấm điểm & UI iOS |
|---|---|---|---|---|
| 1 | `matching_pairs` | *Relie chaque forme...* | U1 Ex 1 (tr. 3), U5 Ex 2 | Chạm nối 2 cột (Tap-to-match), tự xáo trộn cột phải |
| 2 | `inline_choice` | *Souligne / Choisis la forme correcte* | U1 Ex 2 (tr. 3), U3 Ex 1, U6 Ex 2, Bilan Ex 2 & 4 | Nút pill chọn trực tiếp ngay trong câu |
| 3 | `fill_in_blank` | *Complète les phrases / avec un, une, des* | U1 Ex 3–4 (tr. 3), U2 Ex 3–4 (tr. 6), U26 Ex 1–3 | Ô điền text + **Thanh dấu tiếng Pháp** (`é è ê ç à...`) + chấm phân biệt lỗi dấu |
| 4 | `dialogue_fill_blank` | *Complète les questions et réponses / Transforme* | U1 Ex 5 (tr. 3), U2 Ex 7 (tr. 6) | Bong bóng hội thoại Q&A có 1–2 chỗ trống + nghe TTS kiểm tra |
| 5 | `word_order` | *Mets les mots dans le bon ordre* | U1 Ex 6 (tr. 4), U6 Ex 4 (tr. 15) | Chạm chip từ để lắp câu + nút nghe đáp án chuẩn |
| 6 | `crossword_grid` | *Complète la grille* | U1 Ex 7 (tr. 4), U6 Ex 6 (tr. 15) | Lưới ô chữ tương tác 2D có sẵn chữ cái gợi ý + chọn ô theo hàng/cột |
| 7 | `image_prompt_fill` | *Complète (kèm ảnh nghề nghiệp / đồ vật)* | U1 Ex 8 (tr. 4), U2 Ex 1–2 (tr. 5) | Thẻ hình ảnh / biểu tượng trực quan + ô điền câu ngắn |
| 8 | `listening_fill_blank` | *Écoute le CD et complète les phrases* | U2 Ex 5 (tr. 6, Track 2), U8 Ex 10 | Trình phát TTS tiếng Pháp (1.0x & 0.72x chậm) lấy từ *Transcription du CD* (tr. 92–95) |
| 9 | `categorize` | *Classe les mots / phrases dans les groupes* | U2 Ex 6 (tr. 6), U5 Ex 2 (tr. 13), Bilan Ex 1 (tr. 82) | Phân loại thẻ vào 2–3 giỏ (Masculin/Féminin, Groupe A/B, Qui/Qu'est-ce que) |
| 10 | `sentence_transform` | *Reformule avec est-ce que / l'inversion / forme négative* | U10 Ex 1–2 (tr. 26), Bilan Ex 9 (tr. 83) | Chuyển đổi cả câu (hỗ trợ chuẩn hóa dấu gạch nối, viết hoa, dấu hỏi) |
| 11 | `listening_liaison` | *Écoute et indique les liaisons* | U8 Ex 9 (tr. 21) | Chạm vào khoảng trống giữa các từ có nối âm *liaison* sau khi nghe |
| 12 | `listening_cloze_passage` | *Écoute et complète les textes* | U8 Ex 10 (tr. 21) | Đoạn văn dài có nhiều chỗ trống liền mạch kèm nút nghe toàn đoạn |
| 13 | `free_writing` | *Présente les personnages / Forme des phrases / Carte postale* | U13 Ex 1 (tr. 32), U21 Ex 1 (tr. 50), U26 Ex 4 (tr. 62) | Trình soạn thảo có gợi ý mẫu + chấm bằng AI / checklist tiêu chí tự đánh giá |

> **Phạm vi MVP đã triển khai sẵn dữ liệu & UI**: 8 loại đầu tiên + `categorize` (tổng **9/13 loại** bao phủ **100% toàn bộ 15 bài tập của Unité 1 và Unité 2**!).

---

## 2. Thiết kế JSON Content Schema (Polymorphic Payload)

File chuẩn xác thực: [`data/schema/unit.schema.json`](../data/schema/unit.schema.json)

### Nguyên tắc thiết kế
1. **Tách biệt tĩnh (Content) và động (User Progress)**:
   - Nội dung bài học + bài tập đóng gói dạng JSON thuần trong App Bundle (`unit_01.json`, `unit_02.json`, ..., `unit_34.json`) → **hoạt động 100% offline**, không cần server, dễ bổ sung bài mới theo từng batch mà không phải sửa code.
   - Tiến độ người dùng, lịch sử trả lời, thẻ ôn tập SRS và Auto-évaluation lưu trong **SwiftData** (iOS) / SQLite.
2. **Envelope thống nhất + Payload đa hình (`type` discriminator)**:
   - Mọi bài tập đều có chung khung metadata (`id`, `exerciseNumber`, `type`, `instructionFr`, `instructionVi`, `grammarTag`, `difficulty`, `points`, `hasAudio`, `cdTrackNumber`).
   - Trường `payload` thay đổi sạch sẽ theo `type`, giúp Swift `Codable` giải mã trực tiếp sang `enum ExercisePayload` an toàn kiểu (type-safe).
3. **Song ngữ sư phạm Pháp – Việt**:
   - Giữ nguyên văn tiếng Pháp gốc của sách (`titleFr`, `instructionFr`, `bodyFr`, `audioTranscriptFr`) đồng thời bổ sung `titleVi`, `instructionVi`, `explanationVi` cho từng câu nhỏ để giải thích lỗi tức thì.
4. **Chấm lỗi dấu tiếng Pháp thông minh (3 mức kết quả)**:
   - `correct`: khớp hoàn toàn (không phân biệt hoa/thường và khoảng trắng thừa, chấp nhận cả `'` và `’`).
   - `accentWarning`: đúng mặt chữ khi bỏ dấu (`etes` thay vì `êtes`), nhắc người học sửa dấu mà không đánh trượt gay gắt.
   - `incorrect`: sai ngữ pháp/từ vựng → tự động đẩy câu đó vào hàng đợi **SRS (Spaced Repetition)**.

---

## 3. Thiết kế Database Schema (ERD & SwiftData Mapping)

File SQL đầy đủ: [`data/schema/database_schema.sql`](../data/schema/database_schema.sql)

```mermaid
erDiagram
    MODULES ||--o{ UNITS : contains
    UNITS ||--o{ EXERCISES : contains
    EXERCISES ||--o{ EXERCISE_ITEMS : has
    UNITS ||--o| USER_UNIT_PROGRESS : tracks
    EXERCISES ||--o{ EXERCISE_ATTEMPTS : logs
    EXERCISE_ITEMS ||--o| SRS_CARDS : schedules
    AUTO_EVALUATION_CRITERIA ||--o| USER_AUTO_EVALUATIONS : tracks

    UNITS {
        string id PK
        string module_id FK
        int unit_number
        string title_fr
        string title_vi
        json lesson_json
        bool is_available
    }
    EXERCISES {
        string id PK
        string unit_id FK
        string exercise_type
        string grammar_tag
        bool has_audio
        json payload_json
    }
    USER_UNIT_PROGRESS {
        string unit_id PK
        bool theory_completed
        int completed_exercises
        int total_exercises
        float best_accuracy
        int xp_earned
    }
    SRS_CARDS {
        string item_id PK
        string unit_id FK
        string grammar_tag
        float ease_factor
        int interval_days
        int repetitions
        datetime next_review_at
    }
```

### Ánh xạ trực tiếp sang SwiftData trên iOS 17+
Trong app iOS ([`ProgressModels.swift`](../ios/GrammaireActive/App/Persistence/ProgressModels.swift)):
- `UnitProgressRecord` (`@Model`): lưu trạng thái đã đọc lý thuyết, số bài đã hoàn thành, độ chính xác cao nhất, XP và danh sách ID bài đã vượt qua.
- `ExerciseAttemptRecord` (`@Model`): lưu log từng lần trả lời để thống kê điểm yếu theo `grammarTag`.
- `SRSCardRecord` (`@Model`): lưu thẻ ôn tập theo thuật toán **SM-2** (`easeFactor`, `intervalDays`, `repetitions`, `nextReviewDate`) cho các câu làm sai.
- `AutoEvaluationRecord` (`@Model`): lưu 3 trạng thái chuẩn CEFR A1 từ tr. 88 (*Pas encore / Souvent / Toujours*).

---

## 4. Dữ liệu mẫu đã bóc tách hoàn chỉnh

| File | Nội dung | Nguồn PDF |
|---|---|---|
| [`data/curriculum.json`](../data/curriculum.json) | 5 Modules, đầy đủ 34 Unités & 21 tiêu chí Auto-évaluation | Tr. 2 & Tr. 88 |
| [`data/units/unit_01.json`](../data/units/unit_01.json) | **Unité 1: Le verbe être** — 1 bảng chia, 2 thẻ quy tắc, **trọn bộ 8 bài tập** (gồm cả ô chữ Ex 7 lưới 7×6 chính xác từng ô, Ex 6 audio Track 1, Ex 8 gợi ý hình ảnh) | Tr. 3, 4, 92 |
| [`data/units/unit_02.json`](../data/units/unit_02.json) | **Unité 2: Les articles définis et indéfinis** — 2 bảng mạo từ, 3 thẻ quy tắc/Attention!, **trọn bộ 7 bài tập** (gồm Ex 5 nghe Track 2, Ex 6 phân loại A/B, Ex 7 chuyển đổi Track 3) | Tr. 5, 6, 92 |
| [`data/reference/ipa_sounds.json`](../data/reference/ipa_sounds.json) | Bảng phiên âm *Les sons du français* (Nguyên âm, Bán nguyên âm, Phụ âm + mẹo phát âm cho người Việt) | Tr. 89 |
| [`data/reference/conjugations.json`](../data/reference/conjugations.json) | Bảng chia động từ thiết yếu (*Présent* & *Impératif*) | Tr. 90–91 |

### Ghi chú quy trình số hóa cho Unité 3–34
Vì **trang 17–95 của PDF là ảnh scan không có text layer**, pipeline mở rộng sang các bài còn lại sẽ chạy theo 3 bước:
1. Render từng trang PDF sang PNG bằng macOS `PDFKit` (hoặc `pymupdf`).
2. Gửi ảnh trang bài + ảnh trang *Transcription du CD* tương ứng qua Multimodal LLM (Gemini Vision) với Structured Output ép theo `unit.schema.json`.
3. Chạy `swift test` để tự động kiểm tra tính hợp lệ schema, không thiếu đáp án và ô chữ không xung đột tọa độ.
