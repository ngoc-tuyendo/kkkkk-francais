# TODO Plan — Số Hóa & Hoàn Thiện Quyển **Grammaire Active A2**

Kế hoạch chi tiết để triển khai trọn bộ **Grammaire Active A2** (NXB ELI) trên ứng dụng **Grammaire Active (iOS & macOS)**, kế thừa toàn bộ quy trình pipeline 6 bước, kiểm duyệt 3 tầng, Exercise Engine 11 widget và hệ thống Tools/Audio đã hoàn thiện thành công cho quyển **A1**.

---

## 0. Hiện trạng tài nguyên & Đối chiếu A1 vs A2

| Hạng mục | Quyển A1 (Đã hoàn thành) | Quyển A2 (Hiện trạng) |
|---|---|---|
| **Sách gốc PDF** | `books/Grammaire active A1.pdf` (95 tr.) | `books/Grammaire active A2.pdf` (95 tr.) — **Đã có** |
| **Đáp án gốc (*Corrigés*)** | `data/levels/a1/answer_key.json` (34 bài / 215 ex + 25 Bilan) | `data/levels/a2/answer_key.json` (**31 bài / 188 ex + 22 Bilan**) — **Đã trích 0-token** |
| **Ảnh render 200 DPI** | `build/rendered/a1/` (95/95 trang) | `build/rendered/a2/` (**95/95 trang — Đã xong**) |
| **Cấu hình `books_config.json`** | `status: "ready"` | `status: "ready"` (**Đã điền đủ dải trang 3–95**) |
| **Manifest `level.json` & `catalog.json`** | 5 modules, 34/34 Unités `LIVE`, `plannedUnitCount: 34` | **5 modules, 31 Unités indexed (`plannedUnitCount: 31`)**, 22 tiêu chí `autoEvaluation`, đã nối xoắn ốc A1↔A2↔B1↔B2 |
| **Units JSON** | `data/levels/a1/units/a1_u01..34.json` (**34/34 LIVE**) | `data/levels/a2/units/` (**31/31 LIVE**: trọn bộ Module 1–5, **188/188 bài tập — HOÀN THÀNH**) |
| **CD Transcripts** | `cd_transcripts.json` (42 track + Track 43 IPA, tr. 92–95) | `data/levels/a2/cd_transcripts.json` (**READY: 33/33 track chunked · 274/274 mục có `[startSec, endSec]` — 0 lỗi**) |
| **Audio MP3 gốc** | `data/audios/a1/` (44 file MP3, đã align 42/42 track = 344 câu) | `data/audios/a2/` (**34 file MP3 — Đã map & đồng bộ đủ 33/33 track `a2_cd_01..33.mp3` vào App Bundle**) |
| **Tableau des conjugaisons** | 21 động từ (*Présent* & *Impératif*, tr. 90–91) | **41 động từ A1–A2** (đủ 39 động từ tr. **86–90** + 2 động từ A1, **5 thì/thức + Participe passé — HOÀN THÀNH**) |
| **Auto-évaluation & Bilan** | Tr. 82–87 (Bilan 25 bài), tr. 88 (Auto-évaluation) | Tr. **78–83** (`bilan.json`: **23 bài / 167 câu / 200 điểm + `BilanExamView` — HOÀN THÀNH**), tr. **84** (Auto-évaluation **22 tiêu chí — Đã nối `SelfEvaluationView`**), tr. **85** (*Les sons du français*) |

---

## Phase 1 — Chuẩn bị, Render PDF & Bootstrap Cấu Trúc A2 (HOÀN THÀNH · 0 token API)

Mục tiêu: hoàn thiện hạ tầng dữ liệu nền (0-token + cấu hình chính xác theo mục lục sách gốc) để toàn bộ 31 Unités A2 sẵn sàng chạy pipeline.

- [x] **1.1 Render toàn bộ 95 trang PDF A2 → PNG 200 DPI (0 token)**
  - Đã chạy `./scripts/digitize_level.sh a2 --render-all` → xuất đủ `95/95` ảnh vào `build/rendered/a2/pages/page_001.png`..`page_095.png` và `manifest.json`.
- [x] **1.2 Cập nhật `scripts/pipeline/books_config.json` cho A2**
  - Đã đối soát trực tiếp từ trang 2 (*Table des matières*) và cập nhật:
    - `status`: `"ready"`
    - `lastUnitEndPage`: `77` (Unit 1–31 nằm trên tr. 3–77)
    - `bilanPages`: `[78, 79, 80, 81, 82, 83]`
    - `autoEvaluationPages`: `[84]`
    - `ipaPages`: `[85]`
    - `conjugationPages`: `[86, 87, 88, 89, 90]`
    - `cdTranscriptPages`: `[91, 92, 93, 94, 95]`
- [x] **1.3 Hoàn thiện `data/levels/a2/level.json` (thay toàn bộ dữ liệu placeholder cũ)**
  - Đã chia 31 Unités thành **5 Modules** (`a2_m01`–`a2_m05`), điền đủ **31 mục `unitsIndex`** đúng trang & tiêu đề sách gốc (tác giả *Carine Mercier-Pontec*) và nhập đủ **22 tiêu chí `autoEvaluation`** từ trang 84 kèm bản dịch tiếng Việt & `linkedUnitIds`.
- [x] **1.4 Sửa `data/catalog.json` & cập nhật Đồ thị Xoắn ốc A1 ↔ A2 ↔ B1 ↔ B2**
  - Đã sửa `plannedUnitCount` của `a2` trong `data/catalog.json`: `32` → `31`.
  - Đã cập nhật lại toàn bộ `nextInSpiralUnitIds` trong `data/levels/a1/level.json` (16 bài A1) và `prerequisiteUnitIds` trong `data/levels/b1/level.json`, `data/levels/b2/level.json` trỏ đúng về ID thật của 31 Unités A2.
- [x] **1.5 Tạo wrapper `scripts/digitize_a2.sh`, đồng bộ Resources & kiểm tra `--inspect`**
  - Đã tạo `scripts/digitize_a2.sh` (`chmod +x`), đồng bộ `./scripts/sync_resources.sh`, xác nhận `--inspect` hiện đủ `31/31` bài + `95/95` PNG + `34` MP3 A2 và PASS `test_pipeline.py` (7/7 tests) + `GrammaireValidator` (0 lỗi cross-level spiral graph).

---

## Phase 2 — Bóc tách & Kiểm duyệt *Transcription du CD audio* A2 (tr. 91–95) (HOÀN THÀNH · 33/33 TRACK)

Mục tiêu: trích xuất chính xác 100% **33 bài nghe** trên 5 trang phụ lục (tr. 91–95) trước khi số hóa Unit để Pass-1 nhúng thẳng transcript chuẩn vào từng bài tập có biểu tượng CD.

> **Ghi chú kỹ thuật:** Gemini API báo `400 recitation` trên tr. 92 do bài `U09 Ex 4` chứa bài thơ *Déjeuner du matin* (Jacques Prévert). Đã chuyển sang **Apple Vision OCR (`fr-FR`) chạy local trên macOS (0 token API)** kết hợp đối soát từng dòng với ảnh scan 200 DPI → ra trọn bộ `33 track / 274 mục` sạch 100%, không tốn quota.

- [x] **2.1 Trích xuất `data/levels/a2/cd_transcripts.json` (33 track / 274 mục)**
  - Đã xác nhận khớp 1-1 với biểu tượng CD in trong sách từ Track `01` (`U01 Ex 4`) đến Track `33` (`U30 Ex 6`) trải trên **24 Unités**:
    - `U01` (Ex 4, 5), `U02` (Ex 4, 5), `U03` (Ex 4, 5), `U04` (Ex 5, 6), `U05` (Ex 3), `U06` (Ex 4), `U07` (Ex 5, 7), `U08` (Ex 5, 6), `U09` (Ex 4, 7), `U10` (Ex 6), `U11` (Ex 5), `U12` (Ex 5), `U13` (Ex 8), `U15` (Ex 5), `U17` (Ex 1, 5), `U19` (Ex 6), `U20` (Ex 1), `U22` (Ex 2), `U25` (Ex 1, 6), `U26` (Ex 5), `U27` (Ex 10), `U28` (Ex 4), `U29` (Ex 7), `U30` (Ex 6).
- [x] **2.2 Đối soát & sửa toàn bộ lỗi OCR trên 5 trang 91–95**
  - Đã tách chuẩn các câu bị gộp số ở `U05 Ex 3` (12 câu), `U08 Ex 6` (6 câu), `U25 Ex 6` (10 câu); chia đúng đoạn cho `U12 Ex 5` (2 đoạn), `U26 Ex 5` (3 đoạn), `U11 Ex 5` (3 đoạn); sửa toàn bộ dấu/dấu câu (`JOËL`, `là-bas`, `À`, `regardé`, `allés`, `entraînés`, `Ce jour-là`, `demandé`, `dîner`, dấu `« »` & `?`).
- [x] **2.3 Kiểm tra Offline 0-token & đồng bộ Bundle**
  - PASS `./scripts/digitize_a2.sh --verify-offline --transcripts` (`33 tracks, 0 timing issue(s)`), `./scripts/digitize_a2.sh --inspect`, `./scripts/sync_resources.sh` (`cd_transcripts_a2.json`) và `GrammaireValidator`.

---

## Phase 3 — Số Hóa Trọn Bộ 31 Unités A2 (188 bài tập) & Kiểm Duyệt 3 Tầng (HOÀN THÀNH 31/31 BÀI)

Áp dụng đúng quy trình đã chứng minh hiệu quả ở A1 theo từng Module:
1. **Pass-1 (`--module a2_m0X --register`)**: ảnh trang 200 DPI + `answer_key.json` + `cd_transcripts.json` → sinh JSON, tự đăng ký `level.json` & `catalog.json`.
2. **Tầng 1 — Offline QA (0 token)**: `./scripts/digitize_level.sh a2 --verify-offline --all-existing`.
3. **Tầng 2 — Pass-2 Vision QA**: `./scripts/digitize_level.sh a2 --verify --units ... --workers 4 --auto-fix` (kiểm tra 5 trục: OCR, đáp án ngữ pháp, biến thể `accepted`, khớp CD, giải thích sư phạm tiếng Việt).
4. **Tầng 3 — Swift Validator**: `cd ios && swift run GrammaireValidator`.

### Module 1 (`a2_m01`) — Pronoms, présents irréguliers & articulateurs (HOÀN THÀNH 6/6 bài · tr. 3–14 · 31 ex)
- [x] `a2_u01` (tr. 3–4, 6 ex, 2 CD): *Les pronoms possessifs* — đã sửa Ex 1 (2 ô nhận diện *adjectif* + *pronom*), Ex 2 (`ma copine`), Ex 3 (đủ 11 câu kèm ngữ cảnh thay thế), Ex 5 (khớp đúng 6 ô trống hội thoại sách), Ex 6 (bỏ dấu chấm dư).
- [x] `a2_u02` (tr. 5–6, 5 ex, 2 CD): *Les adjectifs et les pronoms interrogatifs*
- [x] `a2_u03` (tr. 7–8, 6 ex, 2 CD): *Les pronoms démonstratifs* — đã bổ sung `audioTranscriptFr` cho Ex 5 và xác minh khớp 100% đáp án.
- [x] `a2_u04` (tr. 9–11, 7 ex, 2 CD): *Le présent des verbes en -endre, -ondre, -andre, -eindre, -oindre, -aindre (3e groupe)* — **đã đối soát & dựng chính xác ô chữ `Ex 7` (`18×24`, đủ 17 từ: 10 ngang + 7 dọc, 108 ô, 0 xung đột giao cắt)**.
- [x] `a2_u05` (tr. 12, 3 ex, 1 CD): *Le présent des verbes en -oir et -oire (3e groupe)*
- [x] `a2_u06` (tr. 13–14, 4 ex, 1 CD): *Quelques articulateurs logiques simples*
- [x] **QA Checkpoint Module 1:** 6/6 bài `LIVE`, đã đăng ký `level.json` & `catalog.json`, đồng bộ App Bundle (`50` JSON files) & PASS 100% `GrammaireValidator` (40 bài A1+A2). *(Ghi chú vận hành: Pass-1 dùng `gemini-3.5-flash-lite` với `--skip-verify` rất nhanh ~12–50s/bài, còn `gemini-3.6-flash` trong Pass-2 dễ bị treo >10p → ưu tiên chạy `--skip-verify` + đối soát trực tiếp ảnh scan & `--verify-offline`).*

### Module 2 (`a2_m02`) — Pronoms compléments, passé composé & relatifs (HOÀN THÀNH 6/6 bài · tr. 15–29 · 37 ex)
- [x] `a2_u07` (tr. 15–16, 7 ex, 2 CD): *Les pronoms COD* — nhúng đủ audio Track 11 (8/8) & Track 12 (6/6).
- [x] `a2_u08` (tr. 17–18, 6 ex, 2 CD): *Les pronoms COI* — nhúng đủ audio Track 13 (12/12) & Track 14 (6/6).
- [x] `a2_u09` (tr. 19–22, 8 ex, 2 CD): *Le participe passé et le passé composé* — gồm bài nghe thơ `Ex 4` (Track 15), `Ex 7` (Track 16: 11/11), `free_writing` `Ex 8`; đã sửa ngôi thứ nhất (`je`) cho 6 câu cuối `Ex 5` (`i07`–`i12`) & bổ sung biến thể giống cái (`allée`/`venue`/`couchée`).
- [x] `a2_u10` (tr. 23–24, 6 ex, 1 CD): *L'accord du participe passé avec être et avoir* — nhúng đủ audio Track 17 (10/10).
- [x] `a2_u11` (tr. 25–27, 5 ex, 1 CD): *Les pronoms relatifs simples : qui, que, où, dont* — gồm `free_writing` `Ex 4` & đã bổ sung đủ cả 3 đoạn đoán nghề `Ex 5` (*boulanger*, *instituteur/professeur*, *pompier*) khớp Track 18 (3/3).
- [x] `a2_u12` (tr. 28–29, 5 ex, 1 CD): *Le participe présent et le gérondif* — nhúng đủ audio Track 19.
- [x] **QA Checkpoint Module 2:** 6/6 bài `LIVE`, đồng bộ App Bundle (`56` JSON + `76` MP3) & PASS 100% `GrammaireValidator` (46 bài A1+A2).

### Module 3 (`a2_m03`) — Négation complexe, en/y & indéfinis (HOÀN THÀNH 6/6 bài · tr. 30–44 · 40 ex)
- [x] `a2_u13` (tr. 30–32, 8 ex, 1 CD): *La négation (ne... pas, plus, guère, jamais, personne, rien)* — nhúng đủ audio Track 20 (`9/9`).
- [x] `a2_u14` (tr. 33–35, 7 ex, 0 CD): *Les pronoms en et y*
- [x] `a2_u15` (tr. 36–37, 6 ex, 1 CD): *Tout* (*tout / toute / tous / toutes*) — nhúng đủ audio Track 21 (`10/10`) & đã tinh chỉnh `Ex 1 i03` (`adverbe`/`pronom`).
- [x] `a2_u16` (tr. 38–40, 7 ex, 0 CD): *Chaque, chacun(e), aucun(e), certain(e)s* — gồm `free_writing` `Ex 7`.
- [x] `a2_u17` (tr. 41–42, 5 ex, 2 CD): *Quelque(s), quelqu'un, quelque chose, quelque part, quelque temps, quelques-un(e)s* — nhúng đủ audio Track 22 (`10/10`) & Track 23 (`6/6`).
- [x] `a2_u18` (tr. 43–44, 7 ex, 0 CD): *N'importe (qui, quoi, quel, lequel, quand, où, comment)*
- [x] **QA Checkpoint Module 3:** 6/6 bài `LIVE`, đồng bộ App Bundle (`62` JSON + `76` MP3) & PASS 100% `GrammaireValidator` (52 bài A1+A2).

### Module 4 (`a2_m04`) — Verbes pronominaux, temps, adverbes & comparaisons (HOÀN THÀNH 6/6 bài · tr. 45–57 · 34 ex)
- [x] `a2_u19` (tr. 45–46, 6 ex, 1 CD): *Les verbes pronominaux* — nhúng đủ audio Track 24 (`10/10`).
- [x] `a2_u20` (tr. 47–48, 5 ex, 1 CD): *Les comparatifs de qualité et de quantité* — nhúng đủ audio Track 25 (`14/14`).
- [x] `a2_u21` (tr. 49–51, 8 ex, 0 CD): *Situer dans le temps (il y a, depuis, dans, pendant, en, pour)* — đã bổ sung `pour` (kèm `pendant`) ở `Ex 5 i03`.
- [x] `a2_u22` (tr. 52–53, 4 ex, 1 CD): *Les adverbes de fréquence* — gồm `free_writing` `Ex 3`, `Ex 4` & nhúng đủ audio Track 26 (`10/10`).
- [x] `a2_u23` (tr. 54–55, 5 ex, 0 CD): *Les adverbes de manière* — **0 lỗi QA** ngay lần 1.
- [x] `a2_u24` (tr. 56–57, 6 ex, 0 CD): *Les superlatifs* — đã sửa lược âm `le moins d'` (`Ex 5 i02`) và `la meilleure` (`Ex 6 i08`).
- [x] **QA Checkpoint Module 4:** 6/6 bài `LIVE`, đồng bộ App Bundle (`68` JSON + `76` MP3) & PASS 100% `GrammaireValidator` (58 bài A1+A2).

### Module 5 (`a2_m05`) — Imparfait, futur, voix passive & discours indirect (HOÀN THÀNH 7/7 bài · tr. 58–77 · 46 ex)
- [x] `a2_u25` (tr. 58–60, 6 ex, 2 CD): *L'imparfait* — nhúng đủ audio Track 27 (`7/7`) & Track 28 (`10/10`).
- [x] `a2_u26` (tr. 61–63, 7 ex, 1 CD): *Raconter au passé : imparfait et passé composé* — **0 lỗi QA**, gồm bài nghe truyện ngắn `Ex 5` (Track 29).
- [x] `a2_u27` (tr. 64–67, 10 ex, 1 CD): *Le futur simple* — đủ 10 bài tập (gồm `free_writing` `Ex 9` & tin nhắn thoại `Ex 10` Track 30, giữ đúng chính tả `seront libres`).
- [x] `a2_u28` (tr. 68–69, 6 ex, 1 CD): *La voix passive* — nhúng đủ audio Track 31 (`8/8`).
- [x] `a2_u29` (tr. 70–72, 7 ex, 1 CD): *Le discours indirect au présent* — nhúng đủ audio Track 32 (`6/6`, giữ đúng chính tả `cet été`).
- [x] `a2_u30` (tr. 73–75, 6 ex, 1 CD): *Les verbes impersonnels au présent, passé, futur* — gồm dự báo thời tiết `Ex 6` (Track 33) & chấp nhận cả `Il faudra` / `Il faut` ở `Ex 5 i04`.
- [x] `a2_u31` (tr. 76–77, 4 ex, 0 CD): *Les adjectifs à double forme et la place des adjectifs* (*beau/bel, nouveau/nouvel, vieux/vieil...*)
- [x] **QA Checkpoint Module 5 & Toàn quyển A2 (31/31 bài):** **31/31 bài LIVE (188/188 bài tập)**, đồng bộ App Bundle (`75` JSON + `76` MP3) & PASS 100% `GrammaireValidator` (**65/65 bài** A1+A2).

---

## Phase 4 — Audio CD A2 (34 file MP3 gốc) & Cắt Chunk `itemTimings` (HOÀN THÀNH 33/33 TRACK · 274/274 CÂU)

Thư mục `data/audios/a2/` có đủ **34 file MP3** (`01 Traccia 1.mp3`..`34 Traccia 34.mp3`: 33 track bài nghe tương ứng `cd_transcripts.json` + Track 34 outro ngắn ~9.8s). Toàn bộ 33/33 track đã được cắt chunk chính xác và đồng bộ vào App Bundle!

- [x] **4.1 Ánh xạ 33 track MP3 & đo thời lượng (`--map-tracks`, 0 token)**
  - Đã ánh xạ `01 Traccia 1.mp3`..`33 Traccia 33.mp3` → `a2_cd_01.mp3`..`a2_cd_33.mp3` kèm `durationSec` trong `data/levels/a2/cd_transcripts.json`.
- [x] **4.2 Cắt chunk tự động bằng khoảng lặng AVFoundation (`--align-heuristic`, 0 token)**
  - Đã tự căn chỉnh 0-token được **12/33 track** (`111` mục, gồm Track `04, 07, 08, 11, 12, 15, 16, 21, 22, 27, 31, 32`).
- [x] **4.3 Căn chỉnh bằng Gemini Audio cho 21 track phức tạp còn lại (`--align-items`)**
  - Đã căn chỉnh toàn bộ **21/21 track còn lại** bằng `gemini-3.5-flash-lite` và rà soát đối chiếu waveform AVFoundation sửa sạch độ lệch cuối ở Track 13 (`U08 Ex 5`: 12/12) & Track 20 (`U13 Ex 8`: 14/14) → đạt **33/33 track · 274/274 mục · 0 lỗi timing**.
- [x] **4.4 Nhúng mốc `[audioStartSec, audioEndSec]` & đồng bộ 33 MP3 vào App Bundle**
  - Đã nhúng mốc thời gian vào toàn bộ 6 bài Module 1 (`a2_u01`–`a2_u06`) và chạy `./scripts/sync_resources.sh` (**76 file MP3** = 43 A1 + 33 A2 vào `ios/GrammaireActive/App/Resources/`), PASS `GrammaireValidator`. *(Các bài Module 2–5 khi số hóa sẽ tự động được nhúng thẳng mốc thời gian từ `cd_transcripts.json` ngay ở Pass-1).*

---

## Phase 5 — Nâng Cấp Reference Tools cho A2 (*Conjugaisons 5 thì*, IPA & Từ điển) (HOÀN THÀNH)

Đây là nâng cấp đặc thù lớn nhất của A2 so với A1: bảng chia động từ sách A2 tăng từ **21 → 39 động từ** (tổng hợp A1–A2 = **41 động từ**) và từ **2 thì → 5 thì/thức + Participe passé**.

- [x] **5.1 Mở rộng Schema & Model `VerbConjugation` hỗ trợ đa thì (tương thích ngược A1)**
  - Đã cập nhật `data/reference/conjugations.json` và `ios/Sources/GrammaireCore/Models/CurriculumModels.swift` (`VerbConjugation` + `VerbConjugation.Tense`): bổ sung `minLevel`, `relatedVerbs`, `auxiliary`, `participePasse`, `futur`, `imparfait`, `passeCompose`, `isPronominal` và `availableTenses`.
  - Đã cập nhật `ios/Sources/GrammaireValidator/main.swift` kiểm duyệt trọn bộ 41 động từ × 5 thì, động từ phản thân, vô nhân xưng và Passé composé agreement.
- [x] **5.2 Nạp trọn bộ 39 động từ *Tableau des conjugaisons* A2 (tr. 86–90) + giữ nguyên 21 động từ A1 (= 41 động từ)**
  - Đã đối soát 100% 39 động từ trên 5 trang sách gốc (cùng 2 động từ riêng của A1 `commencer`, `jeter`), gồm 3 động từ phản thân (`s'asseoir`, `se coucher`, `se lever`), 2 vô nhân xưng (`neiger`, `pleuvoir`) và đầy đủ `relatedVerbs`.
- [x] **5.3 Nâng cấp `ToolboxView` (tab `Verbe`) & Mini-game "60 giây chia động từ"**
  - Trong `ToolboxView` (tab `Verbe`): bổ sung lọc cấp độ (`All · A1 · A2 New`), lọc nhóm có thêm `Pronominal`, thanh chọn thì (`Présent · Passé comp. · Imparfait · Futur`), badge `Participe passé` bấm nghe + trợ động từ (`être`/`avoir`) + danh sách động từ chia cùng nhóm.
  - Trong `ConjugationDrillEngine` & `ConjugationDrillView`: mở rộng 7 chế độ thì (`Présent`, `Passé comp.`, `Imparfait`, `Futur`, `Impératif`, `Mix A1`, `All 5`), 7 phạm vi động từ (`All 41`, `A1 · 21`, `A2 · +20`, `Core 8`, `Group 1`, `Group 3`, `Pronominal`), hỗ trợ tách dạng nhiều từ (phản thân & Passé composé) và tự chấp nhận biến thể hợp giống số (`suis allé` / `suis allée`); đồng thời sửa lỗi macro `#require` và bổ sung test A2 vào `GrammaireCoreTests.swift`.
- [x] **5.4 Đối soát *Les sons du français* A2 (tr. 85) & Minimal Pairs A2**
  - Đã bổ sung nhóm cặp tối thiểu `mp_a2_tenses` (**`A2 [e]/[ɛ]`**: 6 cặp *Passé composé / Futur* vs *Imparfait* như `j'ai mangé`/`je mangeais`, `j'ai parlé`/`je parlais`, `je parlerai`/`je parlais`...) vào `data/reference/ipa_sounds.json`.
- [x] **5.5 Kiểm tra độ phủ Từ điển Fr–Vi cho từ vựng A2**
  - Đã chạy kiểm kê toàn bộ 31 Unités A2 đối chiếu với `data/reference/dictionary_fr_vi.sqlite` (50.207 mục từ + 76.835 biến thể): đạt **88.1% từ duy nhất** (`2.654/3.011`, phần còn lại chủ yếu là đại từ chức năng & tên riêng đã được giải quyết trong luồng Hybrid SQLite + Gemini AI).
  - Đã đồng bộ `conjugations.json` & `ipa_sounds.json` vào App Bundle (`./scripts/sync_resources.sh`), build sạch `GrammairePreview` và PASS 100% `GrammaireValidator` + `swift test`.

---

## Phase 6 — Tinh Chỉnh Exercise Engine, Bilan A2 & Auto-évaluation (HOÀN THÀNH)

- [x] **6.1 Tinh chỉnh Exercise Engine cho đặc thù ngữ pháp A2**
  - Đã nâng cấp `AnswerEvaluator.normalize` trong `ios/Sources/GrammaireCore/Engine/AnswerEvaluator.swift` tự chuẩn hóa khoảng trắng kiểu Pháp trước các dấu `?`, `!`, `:`, `;` (`" ?"` ↔ `"?"`, `" !"` ↔ `"!"`) giúp bài viết lại câu (`sentence_transform`: COD/COI, phủ định, bị động, câu gián tiếp) chấm mượt và không phạt oan lỗi dấu cách.
  - Đã kiểm chứng toàn bộ 31 Unités A2 + `bilan.json` hoạt động tốt với `FillInBlankView`, `InlineChoiceView`, `SentenceTransformView`, `CrosswordGridView` (`U04 Ex 7`) và `FreeWritingView`.
- [x] **6.2 Số hóa & Tích hợp *Bilan* A2 (tr. 78–83 — đủ 23 bài / 167 câu / 200 điểm)**
  - Đã số hóa 0-token trọn bộ 23 bài `Bilan` A2 từ tr. 78–83 kết hợp `answer_key.json["bilan"]` → `data/levels/a2/bilan.json`, mỗi bài gắn `linkedUnitIds` về đúng Unité A2.
  - Đã xây model `BilanExam` / `BilanSection` (`CurriculumModels.swift`), cập nhật `sync_resources.sh` (`bilan_a2.json`) + `CurriculumStore.swift`, xây màn hình thi thử `BilanExamView.swift` (hỗ trợ *Thi trọn bộ 23 bài / 200 điểm*, *Chẩn đoán nhanh 6 chuyên đề trọng tâm*, hoặc chọn từng bài lẻ + **Báo cáo chẩn đoán điểm yếu dẫn thẳng 1 chạm về đúng Unité cần ôn**) và gắn thẻ khởi chạy trực tiếp trên `RoadmapView`.
- [x] **6.3 Xác nhận & nâng cấp *Auto-évaluation* A2 (tr. 84, 22 tiêu chí)**
  - Đã cập nhật `SelfEvaluationView.swift` tự đồng bộ level đang học (`store.selectedLevel`) và hiển thị các badge `A2 · Uxx` (`linkedUnitIds`) ngay trên từng tiêu chí để người học biết cần ôn bài nào.

---

## Phase 7 — Đồng Bộ Bundle, Xcode Project & Kiểm Thử End-to-End

- [x] **7.1 Đồng bộ tài nguyên đa cấp độ vào App Bundle**
  - Đã chạy `./scripts/sync_resources.sh` → copy đủ **76 file JSON** (`level_a2.json`, `cd_transcripts_a2.json`, `bilan_a2.json`, `a2_u01.json`..`a2_u31.json`, `catalog.json`, `conjugations.json`, `ipa_sounds.json`) và **76 file MP3** (`a1_cd_01..43.mp3` + `a2_cd_01..33.mp3`) vào `ios/GrammaireActive/App/Resources/`.
- [ ] **7.2 Đăng ký tài nguyên & file Swift A2 vào Xcode Project**
  - Cập nhật `ios/GrammaireActive/GrammaireActive.xcodeproj/project.pbxproj` (hoặc sinh lại bằng XcodeGen từ `ios/GrammaireActive/project.yml`) để toàn bộ `BilanExamView.swift`, `a2_u01..31.json`, `cd_transcripts_a2.json`, `bilan_a2.json` và `a2_cd_01..33.mp3` được đóng gói khi build lên iPhone thật.
- [x] **7.3 Chạy trọn bộ kiểm thử tự động**
  - Đã PASS 100%: `test_pipeline.py` (7/7), `GrammaireValidator` (65 bài A1–A2 + 23 bài Bilan A2 + 41 động từ × 5 thì), `swift build --product GrammairePreview` và `swift test` (9/9 tests trong `GrammaireCoreTests`).
- [ ] **7.4 Kiểm thử thực tế trên macOS Preview (`./scripts/run_mac_preview.sh`) & iPhone**
  - Level Switcher chuyển mượt `A1 ↔ A2`, Roadmap hiển thị đúng `31/31` bài trong 5 Modules với màu accent `#0F766E`.
  - Đồ thị Xoắn ốc (`Prerequisite` / `Next in spiral`) điều hướng chính xác từ A1 lên A2 và ngược lại.
  - Global Search & Shuffle A1→A2 tìm đúng bài A2; SRS Grammar Review & Vocab Studio lưu thẻ từ bài A2 riêng biệt, bền vững.
  - Kiểm tra thực tế ít nhất 1 bài đại diện cho mỗi dạng phức tạp của A2: `U04 Ex 7` (Crossword), `U06 Ex 4` (Listening passage), `U09 Ex 8` (Free writing + AI Tutor), `U10` (Accord participe passé), `U26` (Imparfait vs Passé composé), `U29` (Discours indirect), và `Tools → Verbe` (39 động từ / 5 thì + Drill 60s).

---

## Tiêu chuẩn hoàn thành (Definition of Done cho A2)

1. **31/31 Unités A2 (188/188 bài tập)** + **33/33 Track CD Audio A2 (`a2_cd_01..33.mp3`)** đã số hóa & cắt chunk, đạt **0 lỗi** ở cả 3 tầng kiểm duyệt (Python Offline + Answer Key đối chiếu, Pass-2 Vision QA, Swift `GrammaireValidator`).
2. **Đồ thị Xoắn ốc A1 ↔ A2** được nối lại theo đúng mục lục thật của sách A2 (`plannedUnitCount: 31`, 22 tiêu chí `autoEvaluation`).
3. **Tableau des conjugaisons** nâng cấp đủ **39 động từ × 5 thì/thức + Participe passé** và chạy mượt trong cả tab `Verbe` lẫn mini-game 60 giây.
4. **App Bundle + `project.pbxproj` + `swift test`** xanh 100%, chạy kiểm thử thực tế không lỗi trên macOS Preview & iPhone.

---

## Runbook lệnh nhanh theo thứ tự thực thi

```bash
# Bước 1–4 (ĐÃ HOÀN THÀNH 100%): 95 trang PDF + 33/33 CD transcripts & MP3 chunks (274/274 câu) + 31/31 Unités A2 LIVE
./scripts/digitize_a2.sh --inspect

# Bước 5 (0 token): Tổng kiểm tra + Sync Bundle + Validator
./scripts/digitize_a2.sh --verify-offline --all-existing --transcripts
./scripts/sync_resources.sh
cd ios && swift run GrammaireValidator && swift test
```
