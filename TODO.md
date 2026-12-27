# TODO Roadmap — Grammaire Active (A1 → B2 · iPhone & macOS)

Lộ trình hoàn thiện ứng dụng học ngữ pháp tiếng Pháp **Grammaire Active** xuyên suốt trọn bộ 4 cuốn sách gốc NXB ELI (**A1 · A2 · B1 · B2** + *Corrigés / Answer Keys* + Audio CD gốc) để học hàng ngày trên **iPhone cá nhân** và **macOS Preview**.

> **Tài nguyên gốc hiện có trong `books/` & `data/audios/`**:
> - **A1:** `Grammaire active A1.pdf` (95 tr.) + `Grammaire active A1 answer key.pdf` (20 tr., full text → `data/levels/a1/answer_key.json`, **34 Unités / 214 bài + 25 bài Bilan**) + **44 track MP3 CD** (`data/audios/a1/`).
> - **A2:** `Grammaire active A2.pdf` (95 tr.) + `Grammaire active A2 answer key.pdf` (20 tr., full text → `data/levels/a2/answer_key.json`, **31 Unités / 188 bài + 22 bài Bilan**). *(Chưa có folder audio MP3 A2)*
> - **B1:** `Grammaire active B1.pdf` (109 tr.) + `Grammaire active B1 answer key.pdf` (21 tr., full text → `data/levels/b1/answer_key.json`, **38 Unités / 199 bài + 38 bài Bilan**, gồm cả *Transcription et solution*). *(Chưa có folder audio MP3 B1)*
> - **B2:** `Grammaire active B2.pdf` (125 tr.) + `Grammaire active B2 answer key.pdf` (30 tr., full text → `data/levels/b2/answer_key.json`, **36 Unités / 233 bài + 36 bài Bilan**, gồm cả *Transcription et solution*). *(Chưa có folder audio MP3 B2)*
>
> **Đã hoàn thành trên App (iOS + macOS Preview)**:
> - Kiến trúc Level Packs A1–B2 (`data/catalog.json`, `data/levels/{a1..b2}/`), Schema JSON v2.0 & SwiftData / `LocalProgressStore` (tự lưu bền vững `~/Library/Application Support/GrammaireActive/local_progress.json`, export/import backup v2 + Undo reset).
> - Điều hướng 4 trục (`CurriculumGraph`: Level Switcher, Shuffle A1→B2, Global Search, giữ trạng thái bài đang học khi chuyển tab & double-tap icon Roadmap về màn đầu).
> - **Trọn bộ trải nghiệm đọc & nghe tự nhiên:**
>   - **Book CD Audio Deck (`Tools → Audio`, tab mặc định):** phân tầng `Level A1–B2 → Module → Unit`, phát từng chunk `[startSec, endSec]` khớp transcript, tap-to-hide/reveal, lặp `1×/2×/3×/5×`, shadowing pause, Lock Screen / AirPods (`MediaPlayer`) + mini-player khi chuyển màn.
>   - **Gemini 3.8 TTS + Cache WAV offline LRU** (500 clip / 60 MB, bảo vệ quota tự chuyển Apple voice + cooldown 10 phút, chọn chế độ `Gemini` / `Cache+Apple` / `Apple` và 9 giọng trong Settings).
>   - **Double-tap từ / Bôi đen cụm → Speak / 0.75×** (`SelectableFrenchText` trên cả iOS & macOS) + chạm bất kỳ ô tiếng Pháp nào trong bảng ngữ pháp để nghe.
> - **Review Studio đồng bộ (Vocab + Grammar):**
>   - **Vocab Studio (`VocabularyStore`):** tự lưu mọi từ tra cứu kèm ngữ cảnh bài học, bộ lọc `All · Due · Frequent · Pinned · Mastered · Nouns · Verbs · Adj · Phrases`, 3 chế độ luyện (Quick Quiz, Active Recall, Audio Loop), lịch nhắc SM-2 chi tiết (`Due now` / `Tomorrow` / `In Xd`), ôn sớm từng từ & xoá có Undo.
>   - **Grammar Review (`SRSReviewView`):** hiển thị đầy đủ ngữ cảnh bài tập tương tác gốc, chế độ `Due` & `All Cards` (kể cả thẻ chưa đến hạn), tìm kiếm, ôn sớm từng thẻ, thanh tiến độ 3 trạng thái & xoá có Undo.
> - **Từ điển nổi Fr·Vi (`FloatingDictionaryOverlay`):** Hybrid SQLite FTS5 offline (50.207 mục từ + 76.835 dạng biến thể, `<3ms`) + Gemini AI + cache bền vững.
> - **Exercise Engine hoàn chỉnh (A1 100%):** 11 widget tương tác (`FillInBlank`, `InlineChoice`, `MatchingPairs`, `WordOrder`, `CrosswordGrid`, `Categorize` vuốt/kéo-thả, `SentenceTransform` word-level diff, `ListeningLiaison`, `ListeningClozePassage`, `LabelDiagram` đồng hồ & bưu thiếp, `FreeWriting` kèm AI Tutor) + `FrenchAccentBar` + chấm 3 mức (`correct` / `accentWarning` / `incorrect`) + làm lại ngay (`Retry`) hoặc sang câu tiếp (`Next`).

---

## Phase 1 — Pipeline Số Hóa Đa Cấp Độ (A1–B2) & Hoàn Thiện Trọn Bộ A1 (Ưu tiên cao)

### 1.1 Kiến trúc Pipeline A1–B2 (Đã nâng cấp hoàn chỉnh)
- [x] **Render PDF → PNG 200 DPI + bóc text layer** bằng macOS `PDFKit` (`scripts/render_pdf_pages.swift`).
- [x] **Trích xuất Answer Key (*Corrigés*) 0-token cho cả 4 cuốn A1–B2** (`scripts/extract_pdf_columns.swift` + `scripts/extract_answer_key.py` → `data/levels/{a1,a2,b1,b2}/answer_key.json`: **139 Unités / 834 bài tập + 121 bài Bilan**).
- [x] **Cấu hình đa cấp độ A1–B2 & CLI thống nhất** (`scripts/pipeline/books_config.json`, `scripts/digitize_level.sh`, `scripts/digitize_a1.sh`):
  - Hỗ trợ `--extract-toc` để bóc mục lục & dải trang phụ lục cho A2/B1/B2 chỉ trong 1 lệnh khi có token.
  - Tự động nhúng *Corrigés* chính thức của từng Unit vào Pass-1 (`scripts/digitize_unit.py`) để đáp án chuẩn 100% theo NXB ELI ngay từ vòng 1 (kể cả bài nhìn tranh & ô chữ).
- [x] **Hệ thống kiểm duyệt 3 tầng (0-token Offline + Pass-2 Vision QA + Swift Validator)**:
  - Tầng 1 (0 token, `<0.1s`): `scripts/verify_unit.py --offline-only` — kiểm tra schema Python + đối chiếu trực tiếp đáp án với `answer_key.json` (`verify_unit_against_answer_key`) + kiểm tra tính toàn vẹn mốc audio (`verify_cd_transcripts_timings`).
  - Tầng 2 (mặc định bật trong `digitize_unit.py`, tắt nhanh bằng `--skip-verify`): Pass-2 độc lập dùng `gemini-3.6-flash` (tách khỏi `gemini-3.8-flash` của Pass-1) kiểm tra cả **Unit JSON** lẫn **`cd_transcripts.json`**, hỗ trợ chạy song song `--workers 4` và `--auto-fix` (bảo toàn mốc audio + backup `.pre_fix.json` + rollback nếu Swift fail).
  - Tầng 3: `cd ios && swift run GrammaireValidator` + `./scripts/sync_resources.sh`.
- [x] **Nâng cấp Audio Chunking đa cấp độ (`scripts/align_audio.py`)**:
  - Hỗ trợ nhiều định dạng tên file MP3 (`01 Traccia 1`, `Track 01`, `Piste 01`...), bỏ `temperature` đã deprecate cho Gemini 3.5+/4.x, thêm `--align-heuristic` (cắt chunk bằng khoảng lặng AVFoundation không tốn token khi mẫu ngắt câu sạch) và `--verify-timings` (kiểm tra mốc thời gian 0-token).

### 1.2 Hoàn thiện trọn bộ 34 Unités & 43 Track Audio CD của sách A1 (HOÀN THÀNH 34/34 BÀI + 42/42 TRACK AUDIO)
- [x] *Transcription du CD* A1 (`data/levels/a1/cd_transcripts.json`, 42 bài nghe + Track 43 IPA) & đồng bộ 43 MP3 vào bundle.
- [x] Đã sửa toàn bộ 5 điểm phát hiện từ Pass-2 QA trong `data/levels/a1/cd_transcripts.json` (U19 Ex 8 ghép câu tách cột, U15 Ex 3 số đếm, U17 Ex 4 `St-Louis`, U7 Ex 3 & U33 Ex 1 đánh số).
- [x] Module 1 (`a1_u01`–`a1_u06`, 6/6 bài) + align 7 track CD (`Track 1–7`, 62 câu).
- [x] Module 2 (`a1_u07`–`a1_u13`, 7/7 bài) + align 12 track CD (`Track 8–19`, 98 câu).
- [x] Module 3 (`a1_u14`–`a1_u21`, 8/8 bài) — đã số hóa kèm `answer_key.json`, gắn mốc audio CD, đăng ký `level.json`/`catalog.json`/Xcode & PASS `GrammaireValidator`.
- [x] Module 4 (`a1_u22`–`a1_u27`, 6/6 bài, gồm 2 ô chữ `U24 Ex 5` & `U25 Ex 6` khớp 100% tọa độ sách gốc) — đã đăng ký & PASS `GrammaireValidator`.
- [x] Module 5 (`a1_u28`–`a1_u34`, 7/7 bài) — đã đăng ký & PASS `GrammaireValidator`.
- [x] Hoàn tất chunk audio **42/42 track (`Track 1–42`, 344 câu có mốc `[startSec, endSec]` chính xác, 0 lỗi timing)** + nhúng vào toàn bộ 27 bài có audio & đồng bộ vào App Bundle.
- [ ] *(Tùy chọn bổ sung)* Cắt ảnh minh họa trực tiếp từ PDF A1 cho các bài `image_prompt_fill` (thay emoji tạm).

---

## Phase 2 — Hoàn thiện Exercise Engine cho A1 (HOÀN THÀNH 6/6 DẠNG BÀI)

- [x] **`SentenceTransformView` (`sentence_transform`)** với `SentenceDiffEngine` word-level diff highlight (chỉ rõ thiếu/sai dấu gạch nối `-`, sai trật tự từ, sai dấu tiếng Pháp hoặc sai chia động từ + nút *Copy prompt* — U8, U10, U11, U12, U26, U30, U31).
- [x] **Nâng cấp `CategorizeView`** với thao tác vuốt trái/phải kiểu flashcard (xoay thẻ + tem chỉ hướng + xem trước thẻ kế tiếp), kéo-thả trực tiếp vào nhóm mục tiêu, chạm fallback & nút nghe phát âm.
- [x] **`ListeningLiaisonView` (`listening_liaison` — U8 Ex 9):** chạm trực tiếp khoảng trống giữa các từ để đánh dấu nối âm `‿` (hoặc *Pas de liaison*), đồng bộ mốc `[startSec, endSec]` từ CD Track 11.
- [x] **`ListeningClozePassageView` (`listening_cloze_passage` — U8 Ex 10):** đoạn văn nhiều ô điền inline kèm thanh nhập đồng bộ + `FrenchAccentBar` + phát từng đoạn `[startSec, endSec]` / toàn track CD Track 12.
- [x] **`LabelDiagramView` (U16 *Dire l'heure*, U21 *Carte postale*):** mặt đồng hồ analog tương tác kéo kim giờ/phút + stepper + kim đáp án mẫu (U16 Ex 2 & Ex 3 kèm CD Track 24) & bưu thiếp kéo-thả / chạm nhãn (U21 Ex 1 & Ex 2).
- [x] **`FreeWritingView` (`free_writing` — 13 bài A1: U4, U7, U9, U13, U17, U20, U21, U22, U24):** khung viết đơn & đa gợi ý kèm hướng dẫn rubric + tích hợp `WritingTutorService` (Gemini AI Tutor chấm điểm 0–100, sửa câu chuẩn có phát âm và giải thích từng lỗi bằng tiếng Việt) + đối chiếu bài mẫu offline.

---

## Phase 3 — Chế độ Thi thử Bilan & Bản đồ năng lực (A1–B2)

- [ ] **Chế độ Thi thử `Bilan` A1 (tr. 82–87):** thiết kế `bilan.json`, bóc tách đề từ `bilanPages` kết hợp `answer_key.json["bilan"]` (25 bài), xây `BilanExamView` làm liên hoàn & báo cáo điểm yếu dẫn thẳng về đúng Unité cần ôn.
- [ ] **Nâng cấp `Auto-évaluation` (tr. 88) thành Bản đồ năng lực:** tự gợi ý *Pas encore / Souvent / Toujours* theo % hoàn thành `linkedUnitIds` + biểu đồ **Skill Radar** trong tab `Profile`.

---

## Phase 4 — Nâng cấp Tools (IPA, Conjugaison & Audio Drill) (HOÀN THÀNH 3/3)

- [x] **Luyện phân biệt cặp âm IPA (Minimal Pairs) + Audio CD Track 43 (`a1_cd_43.mp3`):** bổ sung trọn bộ 30 âm trang 89 vào `ipa_sounds.json`, nhúng trình phát CD Track 43 (`IPATrack43PlayerCard`: Play/Pause, thanh tua, `-10s/+10s`, `0.75×/1.0×`) ngay đầu tab IPA, cùng `IPAMinimalPairsView` (chế độ *Listen & Quiz* + *Compare Pairs*) luyện phân biệt `[y]/[u]`, `[e]/[ɛ]`, nguyên âm mũi `[ɑ̃]/[ɔ̃]/[ɛ̃]`, `[s]/[z]` và `[ʃ]/[ʒ]`.
- [x] **Hoàn thiện *Tableau des conjugaisons* A1 (tr. 90–91):** xác nhận & đối soát 100% đủ 21 động từ gốc (*Présent* & *Impératif*, kể cả động từ vô nhân xưng `pleuvoir`) + nâng cấp thẻ **Impératif** bấm nghe phát âm từng dạng ngay trong tab `Verbe`.
- [x] **Mini-game "60 giây chia động từ" (`ConjugationDrillView` + `ConjugationDrillEngine`):** hỏi nhanh `đại từ + động từ + thì` (*Présent*, *Impératif*, *Mix*) với 2 chế độ (*Fast Choice* 4 lựa chọn & *Type Form* kèm `FrenchAccentBar`), nhân điểm combo `1.5×/2×/3×`, lưu điểm cao nhất & chuỗi combo dài nhất, và bảng ôn lại ngay các động từ làm sai cuối lượt.

---

## Phase 5 — Tính năng thông minh cho người Việt & AI Tutor

- [ ] **Cài đặt Chế độ Trợ lý dấu tiếng Pháp (Accent Helper Mode):** tùy chọn trong Settings giữa *Dễ* (nhắc nhẹ dấu) vs *Nghiêm ngặt* (bắt buộc đúng dấu).
- [ ] **AI Tutor chấm bài viết tự do (`free_writing`):** sửa lỗi + giải thích 1–2 dòng tiếng Việt.
- [ ] **Luyện nói / Nhại giọng (Shadowing):** dùng Audio CD gốc + `SFSpeechRecognizer` (`fr-FR`) chấm phát âm từng câu.
- [ ] **Roleplay Mini:** hội thoại 3–5 lượt sau các bài giao tiếp (U13, U16, U34).

---

## Phase 6 — Cài đặt & Kiểm thử trên iPhone cá nhân (Xcode 16+)

- [x] Lưu bền vững `LocalProgressStore` + `VocabularyStore` + `tts_cache` trên macOS Preview (`~/Library/Application Support/GrammaireActive/`) và tách biệt hoàn toàn theo sandbox trên iPhone.
- [x] Đăng ký đầy đủ các file Swift & tài nguyên mới (`a1_u07..34`, `cd_transcripts_a1.json`, `a1_cd_01..43.mp3`, `AppBackground.imageset`) vào `ios/GrammaireActive/GrammaireActive.xcodeproj/project.pbxproj`.
- [ ] **Build & Cài trực tiếp lên iPhone thật bằng Xcode 16+:**
  - Cấu hình Signing (Personal Team), chạy `⌘U` (`GrammaireCoreTests`).
  - Kiểm tra thực tế trên iPhone (iOS 17/18+): SwiftData lưu tiến độ/SRS, bàn phím dấu Pháp, phát audio CD nền & Lock Screen / AirPods (kể cả khi gạt im lặng), double-tap/bôi đen → `Speak`.
  - Thiết kế App Icon & Launch Screen, kiểm tra Dark Mode & Dynamic Type.
- [ ] **Đồng bộ iCloud cá nhân (tùy chọn):** bật CloudKit cho SwiftData / backup JSON nếu muốn đồng bộ tự động giữa Mac và iPhone.

---

## Phase 7 — Mở rộng trọn bộ A2 · B1 · B2 *(sách PDF & Answer Key đã có sẵn trong `books/`)*

> Toàn bộ 6 file PDF sách + *Corrigés* của A2, B1, B2 đã nằm trong `books/` và `answer_key.json` đã trích xong 0-token (`A2: 31 bài`, `B1: 38 bài`, `B2: 36 bài`). Khi có Gemini token chỉ cần chạy đúng 4 lệnh cho mỗi cấp độ:

- [ ] **Nạp & số hóa A2 (`books/Grammaire active A2.pdf` — 95 tr., 31 Unités)**
  - [ ] `./scripts/digitize_level.sh a2 --render-all` *(0 token)*
  - [ ] `./scripts/digitize_level.sh a2 --extract-toc` *(bóc Sommaire → tự cập nhật `books_config.json` & `data/levels/a2/level.json`)*
  - [ ] `./scripts/digitize_level.sh a2 --transcripts` *(bóc `cd_transcripts.json` + Pass-2 verify)*
  - [ ] `./scripts/digitize_level.sh a2 --all-missing --register` *(số hóa 31 Unités kèm `answer_key.json` + Pass-2 QA + sync bundle)*
  - [ ] *(Nếu có MP3 CD A2)* Thả vào `data/audios/a2/` rồi chạy `./scripts/digitize_level.sh a2 --align-audio --map-tracks --align-heuristic --align-items --inject-units --verify-timings`.
- [ ] **Nạp & số hóa B1 (`books/Grammaire active B1.pdf` — 109 tr., 38 Unités)**
  - [ ] Chạy cùng quy trình `--render-all` → `--extract-toc` → `--transcripts` → `--all-missing --register` (kết hợp `data/levels/b1/answer_key.json` đã có cả *Transcription et solution*).
- [ ] **Nạp & số hóa B2 (`books/Grammaire active B2.pdf` — 125 tr., 36 Unités)**
  - [ ] Chạy cùng quy trình `--render-all` → `--extract-toc` → `--transcripts` → `--all-missing --register` (kết hợp `data/levels/b2/answer_key.json`).
- [ ] **Hoàn thiện đồ thị Xoắn ốc A1→B2 & dạng bài nâng cao A2–B2**
  - [ ] Nối đầy đủ `prerequisiteUnitIds` & `nextInSpiralUnitIds` xuyên suốt 4 cuốn trên 8 trục chủ điểm.
  - [ ] Xây `ErrorCorrectionView` (`error_correction` — B1–B2), mở rộng `SentenceTransformView` (câu gián tiếp, bị động, đại từ COD/COI), bổ sung `Bilan` A2–B2 & mở rộng `conjugations.json` (*Passé composé, Imparfait, Futur simple, Conditionnel, Subjonctif*).
