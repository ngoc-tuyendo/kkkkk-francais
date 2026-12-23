# Pipeline Số Hóa Sách Đa Cấp Độ — Grammaire Active (A1 · A2 · B1 · B2)

Pipeline chuyển đổi trọn bộ 4 cuốn sách PDF (`books/Grammaire active {A1..B2}.pdf`) + 4 file đáp án gốc (*Corrigés*, full text layer) + audio MP3 CD (`data/audios/<level>/`) thành dữ liệu bài học đạt chuẩn [`data/schema/unit.schema.json`](../../data/schema/unit.schema.json), kèm kiểm duyệt 3 tầng (0-token Answer Key + Pass-2 Vision QA + Swift `GrammaireValidator`).

## Kiến trúc 6 bước (hỗ trợ cả A1, A2, B1, B2)

1. **Trích xuất Answer Key (*Corrigés*) — 0 token API** ([`scripts/extract_pdf_columns.swift`](../extract_pdf_columns.swift) + [`scripts/extract_answer_key.py`](../extract_answer_key.py)):
   - Đọc trực tiếp text layer 2 cột theo đúng thứ tự trái→phải, trên→dưới bằng macOS `PDFKit`.
   - Xuất `data/levels/<level>/answer_key.json` cho toàn bộ Unit + Bilan (A1: 34 bài, A2: 31 bài, B1: 38 bài, B2: 36 bài).
2. **Render PDF → PNG 200 DPI — 0 token API** ([`scripts/render_pdf_pages.swift`](../render_pdf_pages.swift)):
   - Xuất ảnh PNG 200 DPI vào `build/rendered/<level>/pages/page_XXX.png` và trích text layer (nếu có) vào `text/` + `manifest.json`.
3. **Bootstrap Mục lục A2/B1/B2 (`--extract-toc`)** ([`scripts/digitize_unit.py`](../digitize_unit.py)):
   - Đọc trang *Sommaire* của sách scan (A2/B1/B2) → tự động điền `unitsIndex` vào `data/levels/<level>/level.json` và dải trang phụ lục vào [`books_config.json`](books_config.json).
4. **Bóc tách & Kiểm định *Transcription du CD audio* (`--transcripts`)**:
   - OCR trang *Transcription du CD* → `data/levels/<level>/cd_transcripts.json`.
   - Mặc định chạy tiếp Pass-2 verify riêng cho `cd_transcripts.json` (bảo toàn toàn bộ `audioFile`/`durationSec`/`itemTimings`/`ipaAudio` khi auto-fix).
5. **Pass-1 Số hóa Unité + Kiểm duyệt 3 tầng**:
   - **Pass-1 (`gemini-3.8-flash`):** nhận ảnh trang sách + CD transcript + **đáp án chính thức từ `answer_key.json`** → xuất JSON có cấu trúc. Tự động retry nếu Python validator hoặc đối chiếu *Corrigés* báo lỗi `critical`.
   - **Pass-2 Independent QA (mặc định bật, dùng `gemini-3.6-flash`):** [`scripts/verify_unit.py`](../verify_unit.py) đọc lại ảnh trang sách + *Corrigés* + CD transcript, kiểm tra 5 trục (`ocr_fidelity`, `grammar_answer`, `accepted_variants`, `audio_alignment`, `vietnamese_pedagogy`), hỗ trợ `--workers 4` song song và `--auto-fix`.
   - **Offline Deterministic QA (`--verify-offline`, 0 token API):** chạy Python schema validator + đối chiếu toàn bộ đáp án với `answer_key.json` + kiểm tra mốc audio + Swift `GrammaireValidator`.
6. **Căn chỉnh & Cắt Chunk Audio CD (`scripts/align_audio.py`)**:
   - `--map-tracks`: ánh xạ file MP3 trong `data/audios/<level>/` → `<level>_cd_NN.mp3` + đo `durationSec`.
   - `--align-heuristic` (**0 token**): đo khoảng lặng bằng `AVFoundation` ([`scripts/detect_audio_segments.swift`](../detect_audio_segments.swift)), tự cắt chunk cho các track có số đoạn nói khớp sạch số câu.
   - `--align-items` (Gemini audio): căn chỉnh các track phức tạp/hội thoại còn lại.
   - `--inject-units` & `--verify-timings`: nhúng `[audioStartSec, audioEndSec]` vào từng bài và kiểm tra toàn vẹn mốc thời gian (0 token).

---

## Cài đặt & Lệnh thường dùng ([`scripts/digitize_level.sh`](../digitize_level.sh))

```bash
# Kiểm tra tổng quan tài nguyên từng cấp độ (0 token)
./scripts/digitize_level.sh a1 --inspect
./scripts/digitize_level.sh a2 --inspect
./scripts/digitize_level.sh b1 --inspect
./scripts/digitize_level.sh b2 --inspect

# 1. Trích Answer Key (0 token) — đã chạy sẵn cho cả A1–B2
python3 scripts/extract_answer_key.py --level all

# 2. Kiểm tra Offline 0-token (Schema + đối chiếu Answer Key + mốc Audio)
./scripts/digitize_level.sh a1 --verify-offline --all-existing --transcripts

# 3. Render toàn bộ ảnh trang PDF (0 token)
./scripts/digitize_level.sh a2 --render-all

# 4. Cắt chunk audio không tốn token (heuristic) + kiểm tra mốc thời gian
./scripts/digitize_level.sh a1 --align-audio --align-heuristic --tracks 20-42 --verify-timings
```

### Lệnh dùng Gemini API (chạy khi có token/quota)

```bash
export GEMINI_API_KEY="your-gemini-api-key"

# Bootstrap mục lục cho A2 / B1 / B2 (chỉ chạy 1 lần mỗi cuốn)
./scripts/digitize_level.sh a2 --extract-toc
./scripts/digitize_level.sh a2 --transcripts

# Số hóa theo Module hoặc toàn bộ bài còn thiếu (mặc định tự chạy Pass-2 verify + sync bundle)
./scripts/digitize_level.sh a1 --module a1_m03 --register
./scripts/digitize_level.sh a1 --all-missing --register

# Chạy nháp nhanh bỏ qua Pass-2 Vision QA (vẫn đối chiếu Answer Key 0-token)
./scripts/digitize_level.sh a1 --units a1_u14 --skip-verify --register

# Chạy riêng Pass-2 Vision QA + tự sửa cho bài đã có hoặc cd_transcripts.json
./scripts/digitize_level.sh a1 --verify --transcripts --auto-fix
./scripts/digitize_level.sh a1 --verify --all-existing --workers 4

# Căn chỉnh audio bằng Gemini cho các track heuristic chưa chắc chắn + nhúng vào Unit JSON
./scripts/digitize_level.sh a1 --align-audio --align-items --tracks 20-42 --inject-units --verify-timings
```
