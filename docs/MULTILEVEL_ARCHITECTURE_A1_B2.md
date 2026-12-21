# Kiến trúc Đa Cấp Độ CEFR (A1 → A2 → B1 → B2) & Thiết kế Điều hướng Thông minh

Tài liệu này mở rộng ứng dụng từ 1 cuốn sách (A1) thành **nền tảng học ngữ pháp tiếng Pháp trọn bộ 4 cấp độ A1 – A2 – B1 – B2** với nguyên tắc:
1. **Zero-code content expansion**: Sau này khi bạn số hóa thêm A2, B1 hoặc B2, chỉ cần bỏ file JSON vào `data/levels/<level>/` và chạy `./scripts/sync_resources.sh` — app tự động nhận diện, mở khóa cấp độ và liên kết vào bản đồ kiến thức mà **không cần sửa code Swift**.
2. **Smart Multi-Axis Navigation**: Không bị bó buộc vào kiểu đọc sách tuyến tính 1 chiều; người học có thể điều hướng linh hoạt theo **4 trục thông minh**.

---

## 1. Kiến trúc Content Packs (`data/levels/`)

Thay vì gộp chung vào một file, toàn bộ dữ liệu được tách thành **Level Packs độc lập**, quản lý bởi một file điều phối trung tâm [`data/catalog.json`](../data/catalog.json):

```text
data/
├── catalog.json                         # Manifest toàn bộ 4 cấp độ (A1–B2) + 8 Trục chủ điểm (Grammar Concepts)
├── schema/
│   ├── unit.schema.json                 # Schema v2.0.0 hỗ trợ cefrLevel: A1|A2|B1|B2, conceptIds, prerequisites
│   └── database_schema.sql              # SQLite/SwiftData DDL v2.0 với bảng levels, grammar_concepts, unit_links
├── levels/
│   ├── a1/
│   │   ├── level.json                   # Metadata, Modules, 34 Units index, 21 tiêu chí Auto-évaluation A1
│   │   └── units/
│   │       ├── a1_u01.json              # Đã bóc tách đầy đủ
│   │       └── a1_u02.json              # Đã bóc tách đầy đủ
│   ├── a2/
│   │   ├── level.json                   # Khung sẵn A2 (Passé composé, Imparfait, COD/COI, Comparatif...)
│   │   └── units/                       # (Sẵn sàng thả a2_u01.json ... vào đây!)
│   ├── b1/
│   │   ├── level.json                   # Khung sẵn B1 (Subjonctif, Conditionnel, Pronoms relatifs, Discours indirect...)
│   │   └── units/
│   └── b2/
│       ├── level.json                   # Khung sẵn B2 (Concordance des temps, Nuances subjonctif, Passif, Connecteurs...)
│       └── units/
└── reference/
    ├── ipa_sounds.json                  # Dùng chung toàn app (có thể mở rộng lọc theo cấp)
    └── conjugations.json                # Bảng chia động từ mở rộng thêm các thì A2/B1/B2 (passé composé, imparfait, futur, subjonctif...)
```

### Quy ước đặt tên ID toàn cục (Namespaced IDs — chống xung đột 4 sách)
Mỗi thực thể đều mang tiền tố cấp độ:
- Level ID: `a1`, `a2`, `b1`, `b2`
- Module ID: `a1_m01`, `a2_m01`, `b1_m01`, `b2_m01`
- Unit ID: `a1_u01` … `a1_u34`, `a2_u01` …, `b1_u01` …, `b2_u01` …
- Exercise ID: `a1_u01_ex01`, Item ID: `a1_u01_ex01_i01`
- Concept ID (xuyên cấp độ): `concept_verbs_aux`, `concept_articles`, `concept_gender_number`, `concept_tenses`, `concept_pronouns`, `concept_sentences`, `concept_prepositions`, `concept_communication`

> Nhờ tách rõ ID theo cấp độ, **SwiftData (`UnitProgressRecord`, `SRSCardRecord`, `AutoEvaluationRecord`)** lưu trữ tiến độ đồng thời của cả 4 cấp độ A1–B2 trong cùng một database mà không bao giờ đụng khóa chính hay phải migrate phức tạp!

---

## 2. Cơ chế Điều hướng Thông minh (4 Trục Navigation)

```mermaid
flowchart TD
    Home["Tab Parcours"] --> Resume["1. Smart Resume Banner<br/>(Tiếp tục đúng bài đang học dở + gợi ý bài kế tiếp)"]
    Home --> Switcher["2. Level Switcher Strip<br/>(A1 · A2 · B1 · B2 + vòng % tiến độ từng cấp)"]
    Home --> ViewToggle{"Chế độ xem"}
    ViewToggle -->|Theo cấp độ| LevelRoadmap["Lộ trình Module → Unit của cấp đang chọn"]
    ViewToggle -->|Theo chủ điểm xuyên cấp| SpiralView["3. Grammar Spiral A1 → B2<br/>(VD: Mạo từ A1 → Bộ phận A2 → Lược bỏ B1 → Tu từ B2)"]
    Home --> Search["4. Global Smart Search (⌘ / Kính lúp)<br/>Tìm xuyên A1–B2 theo tiếng Pháp, tiếng Việt, tag ngữ pháp"]

    UnitDetail["UnitDetailView"] --> SpiralBar["Thanh liên kết Spiral:<br/>← Kiến thức nền (Prerequisite) | Nâng cao tiếp theo (Next Level) →"]
    SRS["Tab Révision (SRS)"] -->|Lọc theo cấp A1/A2/B1/B2| ReviewCard["Thẻ ôn tập + nút 'Xem lại lý thuyết bài gốc'"]
```

### Chi tiết 4 điểm "thông minh" trong trải nghiệm người dùng

1. **Level Switcher trực quan + Vòng tiến độ CEFR (Top Strip)**
   - Luôn ghim ở đầu tab **Parcours**: 4 viên nang màu sắc chuẩn CEFR (`A1` Xanh hải quân · `A2` Xanh ngọc · `B1` Hổ phách · `B2` Đỏ đô).
   - Mỗi viên nang hiện số bài đã sẵn sàng & vòng tròn % hoàn thành riêng của cấp đó. Chuyển qua lại giữa A1 ↔ A2 ↔ B1 ↔ B2 chỉ tốn **1 chạm**, không cần quay ra màn hình cài đặt.

2. **Smart Resume Card ("Học tiếp ngay")**
   - Tự động tính toán dựa trên `lastStudiedAt` trong SwiftData: hiển thị đúng bài đang học dở gần nhất (ở bất kỳ cấp độ nào) hoặc tự gợi ý bài kế tiếp chưa hoàn thành kèm 1 nút bấm nhảy thẳng vào màn hình bài học.

3. **Chế độ "Xoắn ốc Ngữ pháp" (Grammar Spiral — `Theo chủ điểm A1 → B2`)**
   - Ngữ pháp tiếng Pháp lặp lại theo hình xoắn ốc qua các cấp. Ví dụ chủ điểm **Động từ & Các thì**:
     - `A1`: *être / avoir / présent -er, -ir, -re / gallicismes*
     - `A2`: *Passé composé / Imparfait / Futur simple*
     - `B1`: *Plus-que-parfait / Conditionnel présent / Subjonctif présent*
     - `B2`: *Subjonctif passé / Concordance des temps / Voix passive*
   - Trong mỗi màn hình `UnitDetailView`, app tự động render **Thanh chuỗi kiến thức (Spiral Ladder)** cho phép người học nhìn thấy bài này nối từ kiến thức nền nào ở cấp thấp hơn (`prerequisiteUnitIds`) và sẽ nâng cấp lên bài nào ở cấp cao hơn (`nextInSpiralUnitId`). Khi đang học A2/B1 bị quên kiến thức gốc, chỉ cần **1 chạm** để mở lại bảng lý thuyết A1!

4. **Tìm kiếm thông minh toàn cục (Global Search) & Bộ lọc cấp độ trong SRS / Profil**
   - Thanh tìm kiếm ngay trên màn hình chính lọc tức thì trên **tất cả các Unit của cả 4 cấp độ A1–B2** (theo tên tiếng Pháp, nghĩa tiếng Việt, số bài hoặc chủ điểm).
   - **Tab Révision (SRS)**: Có bộ lọc chip `Tất cả · A1 · A2 · B1 · B2` để người học tập trung ôn riêng cho kỳ thi DELF A1 hay DELF B1, kèm nút **"Xem lại lý thuyết"** nhảy thẳng về đúng `UnitDetailView` của thẻ bị sai.
   - **Tab Profil**: Cho phép chọn xem **Bảng Auto-évaluation** riêng cho từng cấp độ (A1 có 21 tiêu chí, A2/B1/B2 có bảng tiêu chí riêng theo từng sách) + biểu đồ tổng quan năng lực A1 → B2.

---

## 3. Mở rộng Exercise Engine cho trình độ cao hơn (A2 – B1 – B2)

Schema `unit.schema.json` v2.0 đã chừa sẵn đường nâng cấp cho các dạng bài đặc thù của sách A2/B1/B2:
- **A1 (9/13 loại đã có UI)**: Nối cặp, chọn inline, điền từ, hội thoại, xếp câu, ô chữ, nhìn hình, nghe điền, phân loại.
- **A2–B1 (đã có trong schema, dễ bổ sung widget)**:
  - `sentence_transform`: Viết lại câu (câu gián tiếp *discours indirect*, câu bị động *voix passive*, thay thế đại từ COD/COI).
  - `listening_cloze_passage`: Nghe và điền đoạn văn dài nhiều chỗ trống.
  - `error_correction` *(mới v2.0)*: Tìm và sửa lỗi sai trong câu/đoạn văn (rất phổ biến ở B1–B2).
  - `connector_cloze` *(mới v2.0)*: Chọn liên từ logic (*bien que, malgré, afin de, pourtant...*) cho B1–B2.
- **B2**: `free_writing` có rubric tự chấm / AI Tutor chấm lập luận & sắc thái (*nuances*).

---

## 4. Quy trình thêm sách A2 / B1 / B2 sau này (Chỉ 3 bước)

1. Bóc tách từng bài từ PDF A2/B1/B2 thành file JSON theo đúng `data/schema/unit.schema.json` (ví dụ `data/levels/a2/units/a2_u01.json`).
2. Cập nhật `isAvailable: true` trong `data/levels/a2/level.json` (và bổ sung `prerequisiteUnitIds` / `conceptIds` nếu cần).
3. Chạy 2 lệnh:
   ```bash
   ./scripts/sync_resources.sh
   cd ios && swift run GrammaireValidator
   ```
   `GrammaireValidator` sẽ tự động quét **tất cả** các cấp độ hiện có, xác thực toàn bộ JSON + liên kết xoắn ốc (`prerequisiteUnitIds` không bị gãy) và báo kết quả ngay lập tức.
