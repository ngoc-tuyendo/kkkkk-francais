# TODO Roadmap — Grammaire Active A1 (Bản iPhone cá nhân)

Danh sách các hạng mục triển khai tập trung hoàn thiện trọn bộ cuốn ***Grammaire active A1*** (34 Unités + Bilan + Auto-évaluation + IPA + Chia động từ + 43 track Audio CD gốc) để cài đặt và học trực tiếp trên **iPhone cá nhân**.

> **Định hướng phạm vi**:
> - **Ưu tiên 100% cho A1** từ Phase 1 → Phase 6 (cài đặt và dùng hoàn chỉnh trên iPhone cá nhân; không phát hành App Store nên giữ nguyên toàn bộ nội dung, hình ảnh và audio CD gốc của sách).
> - **A2 · B1 · B2** được gom gọn xuống **Phase 7** (tùy chọn mở rộng sau khi học xong A1; nền kiến trúc Level Packs đã sẵn sàng).
>
> **Đã hoàn thành trong MVP**:
> - Kiến trúc Level Packs (`data/catalog.json`, `data/levels/a1/`), Schema JSON v2.0 & SQLite/SwiftData DDL v2.0.
> - Điều hướng thông minh (`CurriculumGraph`: Smart Resume, Global Search, liên kết chủ điểm).
> - Dữ liệu mẫu trọn bộ **A1 · Unité 1 (*être*, 8 bài)** & **A1 · Unité 2 (*articles*, 7 bài)** + Bảng IPA (tr. 89) + 8 động từ mẫu (tr. 90–91).
> - 6 Exercise Widgets tương tác (phủ 9/13 loại bài A1) + `FrenchAccentBar` + Chấm điểm 3 mức (`correct` / `accentWarning` / `incorrect`) + Hàng đợi ôn tập SM-2 SRS + Auto-évaluation A1 + TTS `AVSpeechSynthesizer` (`fr-FR`, 1.0x & chậm).
> - Native iOS Xcode project (`ios/GrammaireActive/`) + macOS Preview (`./scripts/run_mac_preview.sh`) + CLI Validator (`swift run GrammaireValidator`).

---

## Phase 1 — Số hóa trọn bộ nội dung & Audio CD sách A1 (Ưu tiên cao)

> **Phạm vi Phase 1**: Hoàn thiện pipeline số hóa tự động và bóc tách trọn bộ **`books/Grammaire active A1.pdf`** + **`data/audios/a1/`** (43 track CD gốc).

- [x] **Xây Pipeline số hóa tự động cho `books/Grammaire active A1.pdf`**
  - [x] Viết script render từng trang PDF → PNG + bóc text layer (nếu có) bằng macOS `PDFKit` (`scripts/render_pdf_pages.swift`).
  - [x] Tạo cấu hình ánh xạ sách → trang bài học / *Transcription du CD* (`scripts/pipeline/books_config.json`), khởi tạo sẵn cho **A1** (tr. 3–81 bài học, tr. 92–95 CD transcripts).
  - [x] Viết script bóc tách *Transcription du CD* (tr. 92–95 → `data/levels/a1/cd_transcripts.json`) và gọi Multimodal LLM (Gemini Vision Structured Output qua `google-genai`) xuất JSON từng Unité đúng chuẩn [`data/schema/unit.schema.json`](data/schema/unit.schema.json) (`scripts/digitize_unit.py` + `scripts/digitize_a1.sh`).
  - [x] Nâng cấp & tích hợp kiểm duyệt tự động 2 tầng:
    - Tầng cấu trúc: `cd ios && swift run GrammaireValidator` (kiểm tra schema, số chỗ trống, đáp án, ô chữ, timestamp audio, đồng bộ `level.json`/`catalog.json` & app bundle).
    - Tầng phản biện độc lập Pass-2 (**bắt buộc cho Module 3–5**): `scripts/verify_unit.py` + cờ `--verify` trong `scripts/digitize_unit.py` & `scripts/digitize_a1.sh` (mở lại ảnh trang sách + CD transcript, tự giải lại từng câu ngữ pháp, phát hiện lỗi OCR/đáp án/biến thể `accepted` và tự sửa kèm báo cáo QA tại `build/qa/`).
- [ ] **Hoàn thiện trọn bộ 34 Unités & Audio CD của sách A1 (`data/levels/a1/units/`)**
  - [x] Bóc tách trọn bộ *Transcription du CD audio* (tr. 92–95 → `data/levels/a1/cd_transcripts.json`, 42 bài nghe) & ánh xạ 1:1 sang 43 file MP3 bản gốc (`data/audios/a1/`, gồm Track 43 *Les sons du français*).
  - [x] Xây pipeline căn chỉnh mốc thời gian audio theo từng câu (`scripts/detect_audio_segments.swift` + `scripts/align_audio.py`) và align trọn bộ 7 track CD của Module 1 (62/62 câu trong `a1_u01`–`a1_u06`), tích hợp `AVAudioPlayer` phát audio CD thật (1.0x / 0.78x) kèm fallback TTS trong `SpeechService`.
  - [x] Module 1 — Nền tảng câu: hoàn thiện trọn bộ 6/6 bài (`a1_u01`–`a1_u02` MVP + `a1_u03` *féminin*, `a1_u04` *pluriel*, `a1_u05` *Qui c'est / Qu'est-ce que c'est*, `a1_u06` *avoir*).
  - [x] Module 2 — Giao tiếp & Nhóm 1: hoàn thiện trọn bộ 7/7 bài (`a1_u07` *Décrire une personne*, `a1_u08` *verbes en -er*, `a1_u09` *aller*, `a1_u10` *forme interrogative*, `a1_u11` *forme négative*, `a1_u12` *Oui/Non/Si*, `a1_u13` *Se présenter/saluer/congédier*) + align trọn bộ 12 track audio CD (`Track 8`–`Track 19`) + hoàn tất lượt kiểm định độc lập Pass-2 đối chiếu 1:1 với ảnh sách gốc.
  - [ ] Module 3 — Đời sống hàng ngày: `a1_u14` → `a1_u21` (sở hữu/chỉ định, số đếm, giờ, không gian/thời gian, `faire/venir/dire`, vô nhân xưng, viết bưu thiếp) + align audio CD + **bắt buộc Pass-2 `--verify`**.
  - [ ] Module 4 — Động từ mở rộng & Mệnh lệnh: `a1_u22` → `a1_u27` (nhóm 2 `-ir`, số thứ tự, `vouloir/pouvoir/devoir`, `impératif`, **đồng âm `a/à – et/est` U26**, nhóm 3) + align audio CD + **bắt buộc Pass-2 `--verify`**.
  - [ ] Module 5 — Tinh chỉnh & Thực chiến A1: `a1_u28` → `a1_u34` (số lượng, đại từ nhấn mạnh, `C'est` vs `Il est`, *gallicismes*, `-cer/-ger/-eler`, mời & từ chối) + align audio CD + **bắt buộc Pass-2 `--verify`**.
- [ ] **Thay thế visual tạm bằng hình ảnh cắt trực tiếp từ sách A1**
  - [ ] Cắt ảnh minh họa trực tiếp từ bản scan PDF A1 cho các bài có hình (`image_prompt_fill`: U1 Ex 8, U2 Ex 1–2, U4 Ex 5, U5 Ex 1–2, U7, U13, U21) thay cho emoji tạm trong MVP.

---

## Phase 2 — Hoàn thiện Exercise Engine cho A1 (Các dạng bài còn thiếu)

- [ ] **`SentenceTransformView` (`sentence_transform`)**
  - [ ] Hỗ trợ bài viết lại câu của A1 (U10 `est-ce que` / đảo ngữ thêm `-t-`, U11 phủ định `ne...pas`, Bilan Ex 9).
  - [ ] Hiển thị **word-level diff highlight** chỉ rõ vị trí thiếu dấu gạch nối, sai trật tự hoặc sai chia động từ.
- [ ] **Nâng cấp `CategorizeView` với thao tác vuốt/kéo-thả**
  - [ ] Thêm gesture vuốt trái/phải (kiểu flashcard) hoặc kéo-thả cho bài phân loại giống đực/cái (Bilan Ex 1, U5 Ex 2).
- [ ] **`ListeningLiaisonView` (`listening_liaison` — U8 Ex 9)**
  - [ ] Cho phép chạm trực tiếp vào khoảng trống giữa các từ để đánh dấu vị trí nối âm (*liaison*) nghe được từ audio CD.
- [ ] **`ListeningClozePassageView` (`listening_cloze_passage` — U8 Ex 10)**
  - [ ] Render đoạn văn dài có nhiều ô điền inline kèm nút phát từng đoạn / toàn track CD.
- [ ] **`LabelDiagramView` (U16 *Dire l'heure*, U21 *Carte postale*)**
  - [ ] Widget mặt đồng hồ tương tác cho bài học giờ (U16) và kéo thả nhãn (*nom, adresse, code postal, timbre, signature*) lên bưu thiếp (U21).
- [ ] **`FreeWritingView` (`free_writing` — U4 Ex 5, U13, U21, U26 Ex 4, U34)**
  - [ ] Trình soạn thảo câu/đoạn ngắn có gợi ý khung câu + tích hợp AI Tutor chấm và giải thích lỗi (xem Phase 5).

---

## Phase 3 — Chế độ Thi thử Bilan A1 & Bản đồ năng lực A1

- [ ] **Chế độ Thi thử `Bilan` A1 (tr. 82–87)**
  - [ ] Thiết kế schema `bilan.json` và bóc tách trọn bộ đề Bilan A1 (giữ đúng thang điểm từng bài: `/20`, `/6`, `/8`, `/10`, `/5`).
  - [ ] Xây `BilanExamView`: làm bài liên hoàn không hiện đáp án giữa chừng, có đồng hồ bấm giờ tùy chọn.
  - [ ] Màn hình **Báo cáo kết quả Bilan**: tổng điểm, phân tích điểm yếu theo `grammarTag`, và nút **1-chạm dẫn thẳng về đúng Unité A1 cần ôn lại**.
- [ ] **Nâng cấp `Auto-évaluation` A1 (tr. 88) thành Bản đồ năng lực thông minh**
  - [ ] Tự động tính gợi ý mức độ (*Pas encore / Souvent / Toujours*) cho 21 tiêu chí A1 dựa trên % hoàn thành & độ chính xác của các `linkedUnitIds` tương ứng.
  - [ ] Bổ sung biểu đồ **Skill Radar** (Ngữ pháp cơ bản, Chia động từ, Giao tiếp, Nghe hiểu, Đọc/Viết) trong tab `Profil`.

---

## Phase 4 — Nâng cấp Bộ công cụ Tra cứu (Toolbox) & Audio CD A1

- [x] **Nút Từ điển nổi dịch nhanh Pháp ↔ Việt (`FloatingDictionaryOverlay` — Hybrid Offline + Gemini AI)**
  - [x] Nút tròn nổi (`Fr·Vi`) kéo thả tự do mọi vị trí (hút dính mép trái/phải, tự làm mờ khi rảnh, nhớ vị trí, hoạt động xuyên suốt cả màn hình chính lẫn trong lúc làm bài tập) + nút bật/tắt & nhập `GEMINI_API_KEY` trong `SettingsSheetView`.
  - [x] Tầng 1 Offline (SQLite + FTS5): đóng gói trọn bộ dữ liệu mở **Kaikki/Wiktionary (Fr–Vi) + Lexique 3.83 + 267 từ A1 chuẩn hóa** (`data/reference/dictionary_fr_vi.sqlite`, **50.207 mục từ + 76.835 dạng chia động từ/số nhiều**, ~17.5 MB, đọc bằng `SQLite3` native `<3ms` không cần thư viện ngoài).
  - [x] Tầng 2 Gemini AI + Cache bền vững: dịch câu dài/từ mới qua Gemini Interactions API (`gemini-3.5-flash-lite` + fallback), tự lưu cache offline (`dictionary_cache.json`), kèm nút nghe phát âm (`SpeechService`) & nút 1-chạm lưu từ mới vào hàng đợi ôn tập **Révision (SRS)**.
- [ ] **Luyện phân biệt cặp âm IPA cho người Việt (Minimal Pairs) + Audio Track 43**
  - [ ] Tích hợp phát Audio CD Track 43 (*Les sons du français*, `a1_cd_43.mp3`) ngay trong tab IPA.
  - [ ] Thêm chế độ nghe & phân biệt cặp âm dễ nhầm: `[y]` vs `[u]` (*tu/tout*, *rue/roue*), `[e]` vs `[ɛ]`, nguyên âm mũi `[ɑ̃]` / `[ɔ̃]` / `[ɛ̃]`, `[s]` vs `[z]` (*poisson/poison*).
- [ ] **Hoàn thiện *Tableau des conjugaisons* A1 (tr. 90–91)**
  - [ ] Nạp đủ 100% động từ trang 90–91 của sách A1 (*Présent* & *Impératif*).
- [ ] **Mini-game "Tốc độ 60 giây chia động từ A1" (`ConjugationDrillView`)**
  - [ ] Hỏi ngẫu nhiên `đại từ + động từ A1 + Présent/Impératif` trong 60 giây, có combo streak và lưu điểm cao nhất.
- [x] **Tích hợp Audio CD gốc cho các bài nghe A1 (`data/audios/a1/`)**
  - [x] Đồng bộ 43 track MP3 chuẩn A1 (`a1_cd_01.mp3`..`a1_cd_43.mp3`) qua `scripts/sync_resources.sh`, phát trực tiếp từng câu theo timestamp `[audioStartSec, audioEndSec]` + nút nghe toàn track `CD #N` với tốc độ thường/chậm (0.78x).
  - [ ] Chạy `scripts/align_audio.py --tracks 20-42 --inject-units` để hoàn tất căn chỉnh timestamp cho toàn bộ Module 3–5 của A1 (Module 1–2 `Track 1–19` đã hoàn tất).

---

## Phase 5 — Tính năng "ăn điểm" cho người Việt & AI Tutor (A1)

- [ ] **Cài đặt chế độ Trợ lý dấu tiếng Pháp (Accent Helper Mode)**
  - [ ] Thêm tùy chọn trong `SettingsSheetView`: **Chế độ Dễ** (chấp nhận không dấu, chỉ hiện nhắc nhẹ) vs **Chế độ Nghiêm ngặt** (bắt buộc đúng dấu mới tính trọn điểm).
- [ ] **AI Tutor chấm bài viết tự do A1 (`free_writing`)**
  - [ ] Tích hợp Gemini API chấm bài viết câu/bưu thiếp/lời mời (U4 Ex 5, U13, U21, U26, U34), trả về bản sửa lỗi + giải thích ngắn gọn 1–2 dòng bằng tiếng Việt.
- [ ] **Luyện nói / Nhại giọng (Shadowing)**
  - [ ] Tận dụng *Transcription du CD* + Audio CD gốc kết hợp Apple `SFSpeechRecognizer` (`fr-FR`) để đọc theo từng câu, so sánh transcript và highlight các từ phát âm chưa rõ.
- [ ] **Roleplay Mini sau các bài giao tiếp A1**
  - [ ] Mở khóa đoạn hội thoại ngắn 3–5 lượt với AI ngay sau khi hoàn thành U13 (*Chào hỏi*), U16 (*Hỏi giờ*), U34 (*Mời & từ chối*) — ép vận dụng đúng cấu trúc vừa học.

---

## Phase 6 — Hoàn thiện Kỹ thuật & Cài đặt lên iPhone cá nhân

> **Mục tiêu**: Build mượt và cài trực tiếp lên iPhone cá nhân để học hàng ngày (không phát hành App Store).

- [ ] **Ẩn/thu gọn các cấp độ chưa có dữ liệu (A2–B2) trên UI khi chỉ học A1**
  - [ ] Ưu tiên mặc định màn hình A1 gọn gàng (ẩn hoặc gộp các tab/chip A2–B2 đang trống cho đến khi kích hoạt Phase 7).
- [ ] **Lưu bền vững cho `LocalProgressStore` trên bản macOS Preview (`MAC_PREVIEW`)**
  - [ ] Tự động lưu/đọc tiến độ ra file JSON trong `~/Library/Application Support/GrammaireActive/` để không mất dữ liệu khi tắt cửa sổ preview.
- [ ] **Kiểm thử & Cài trực tiếp lên iPhone cá nhân bằng Xcode 16+**
  - [ ] Mở `ios/GrammaireActive/GrammaireActive.xcodeproj`, cấu hình Signing (Personal Team), chạy `⌘U` (`GrammaireCoreTests`).
  - [ ] Chạy thử trên iPhone thật (iOS 17/18+): kiểm tra SwiftData lưu tiến độ/SRS, bàn phím dấu tiếng Pháp, phát audio CD thật qua loa ngoài/AirPods (kể cả khi bật nút gạt im lặng).
  - [ ] Thiết kế App Icon, Launch Screen và kiểm tra hiển thị Dark Mode / Dynamic Type gọn đẹp trên màn hình iPhone của mình.
- [ ] **Đồng bộ iCloud cá nhân (tùy chọn)**
  - [ ] Bật iCloud CloudKit (tích hợp sẵn với SwiftData) nếu muốn đồng bộ tiến độ giữa máy Mac và iPhone cá nhân.

---

## Phase 7 — Mở rộng A2 · B1 · B2 (Tùy chọn sau khi học xong A1)

> Tất cả nội dung, dạng bài tập và ngữ pháp từ trình độ A2 trở lên được để gọn tại đây để triển khai sau khi hoàn thành A1.

- [ ] **Nạp sách PDF & Audio CD của A2, B1, B2**
  - [ ] Đưa 3 cuốn PDF vào `books/` và audio vào `data/audios/{a2,b1,b2}/`, khai báo trong `scripts/pipeline/books_config.json`.
  - [ ] Chạy `scripts/render_pdf_pages.swift` bóc mục lục thực tế và cập nhật trọn bộ `unitsIndex`, `modules`, `autoEvaluation` cho `data/levels/{a2,b1,b2}/level.json`.
  - [ ] Liên kết hoàn chỉnh toàn bộ `prerequisiteUnitIds` & `nextInSpiralUnitIds` xuyên suốt 4 cuốn trên 8 trục xoắn ốc.
  - [ ] Chạy lại pipeline Phase 1 (`scripts/digitize_unit.py --level a2|b1|b2` + `scripts/align_audio.py --level a2|b1|b2`) để số hóa toàn bộ bài học & audio CD.
- [ ] **Mở rộng Exercise Engine cho dạng bài đặc thù A2–B2**
  - [ ] Mở rộng `SentenceTransformView` cho câu gián tiếp (*discours indirect*), câu bị động (*voix passive*) và thay thế đại từ COD/COI (A2–B2).
  - [ ] Xây `ErrorCorrectionView` (`error_correction` — B1–B2): chạm chọn từ/cụm từ sai trong câu và nhập bản sửa đúng.
  - [ ] Mở rộng `ListeningClozePassageView`, `connector_cloze` (liên từ lập luận) và `FreeWritingView` (chấm lập luận & sắc thái B1–B2).
- [ ] **Mở rộng Bilan, Chia động từ & Kiểm tra đầu vào đa cấp độ**
  - [ ] Bóc tách và tích hợp đề thi thử **Bilan A2, B1, B2**.
  - [ ] Mở rộng `conjugations.json` thêm các thì: *Passé composé, Imparfait, Futur simple* (A2), *Conditionnel, Subjonctif présent* (B1–B2) + bộ lọc cấp độ A1/A2/B1/B2 trong `ConjugationDrillView`.
  - [ ] **Placement Quick Check**: bài test nhanh 10–15 câu đánh giá trình độ A1–B2 (nếu cần xác định điểm bắt đầu khi chuyển lên sách mới).
