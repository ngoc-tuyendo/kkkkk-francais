# Pipeline Số Hóa Sách — Grammaire Active (A1 trước, sẵn sàng mở rộng A2–B2)

Pipeline chuyển đổi sách PDF ảnh scan trong `books/` thành các file JSON bài học đạt chuẩn [`data/schema/unit.schema.json`](../../data/schema/unit.schema.json) và tự động kiểm duyệt qua Swift `GrammaireValidator`.

## Kiến trúc 5 bước (bắt buộc 2-pass Digitize → Verify cho Module 3–5)

1. **Render PDF → PNG + bóc text layer (macOS `PDFKit`)**: [`scripts/render_pdf_pages.swift`](../render_pdf_pages.swift)
   - Không cần cài thêm thư viện ngoài; dùng native `PDFKit` + `CoreGraphics`.
   - Xuất ảnh PNG 200 DPI vào `build/rendered/<level>/pages/page_XXX.png` (đã nằm trong `.gitignore`), bóc text layer (nếu trang có text như tr. 1–16 của A1) vào `text/page_XXX.txt` và ghi `manifest.json`.
2. **Bóc tách *Transcription du CD audio* 1 lần duy nhất**:
   - Đọc trọn 4 trang `92–95` của A1 qua Gemini Vision Structured Output → lưu `data/levels/a1/cd_transcripts.json`.
   - Khi số hóa từng Unité, pipeline tự ghép đúng transcript của bài đó vào prompt.
3. **Pass 1 — Bóc tách từng Unité qua Gemini Vision Structured Output**: [`scripts/digitize_unit.py`](../digitize_unit.py)
   - Dùng `google-genai` SDK mới nhất (`client.interactions.create`, mặc định `gemini-3.8-flash`; có thể đổi `--model gemini-3.1-pro-preview` cho các bài có ô chữ hoặc bảng phức tạp).
   - Metadata chuẩn (`id`, `unitNumber`, `moduleId`, `conceptIds`, `prerequisiteUnitIds`, `nextInSpiralUnitIds`, `autoEvaluationIds`, `sourcePages`) được điền tự động từ `data/levels/a1/level.json` để không bao giờ gãy đồ thị Xoắn ốc.
   - Tự động tự sửa lỗi (`--max-retries 2`) nếu Python validator phát hiện sai số chỗ trống `___`, đáp án không nằm trong `options`, hoặc ô chữ xung đột tọa độ.
4. **Pass 2 — Kiểm định độc lập Vision + Ngữ pháp (`--verify` / [`scripts/verify_unit.py`](../verify_unit.py))**:
   - Độc lập mở lại ảnh trang sách gốc + CD transcript và **tự giải lại từng câu tiếng Pháp** đối chiếu với JSON trên 5 trục:
     1. Chính tả / dấu tiếng Pháp & đầy đủ bài tập (OCR fidelity).
     2. Tính đúng đắn của đáp án ngữ pháp (`correctOption`, `blanks`, `pairs`, `acceptedSentences`, `categoryId`, `crossword_grid`).
     3. Độ công bằng của `accepted` variants (dấu nháy `'`/`’`, dấu chấm/hỏi, đại từ tương đương).
     4. Khớp audio CD (`hasAudio`, `cdTrackNumber`, `audioFile`, transcript & mốc thời gian).
     5. Độ chính xác của lời giải thích tiếng Việt (`explanationVi`).
   - Lưu báo cáo QA vào `build/qa/<level>/<unit_id>_qa.json`; khi có lỗi `critical`/`major` và bật `--auto-fix` (mặc định khi dùng `--verify`), tự động sửa, giữ nguyên mốc audio đã căn chỉnh và chạy lại cả Python + Swift `GrammaireValidator`.
5. **Kiểm duyệt Swift & Đồng bộ App Bundle**:
   - Gọi `swift run GrammaireValidator --unit <file>` cho từng bài xuất ra.
   - Khi bật `--register`, tự động bật `isAvailable: true` trong `level.json`, thêm vào `catalog.json`, chạy `./scripts/sync_resources.sh` và chạy toàn bộ `GrammaireValidator`.

---

## Cài đặt & Sử dụng cho sách A1 (`books/Grammaire active A1.pdf`)

### 1. Cấu hình API Key
Đặt biến môi trường `GEMINI_API_KEY` (hoặc tạo file `.env` ở thư mục gốc repo — `.env` đã nằm trong `.gitignore`):

```bash
export GEMINI_API_KEY="your-gemini-api-key"
```

Pipeline dùng `uv` với [`scripts/pipeline/pyproject.toml`](pyproject.toml) để tự quản lý môi trường Python (`google-genai>=2.25.0`, `pydantic>=2.10.0`).

### 2. Các lệnh thường dùng

```bash
# Xem bản đồ toàn bộ 34 Unités A1 (số trang, ảnh đã render, trạng thái JSON)
./scripts/digitize_a1.sh --inspect

# Render toàn bộ 95 trang PDF A1 sang PNG 200 DPI (chạy ~15 giây, có cache)
./scripts/digitize_a1.sh --render-all

# Bước 1: Bóc tách Transcription du CD (tr. 92–95) 1 lần duy nhất
./scripts/digitize_a1.sh --transcripts

# Bước 2: Chạy thử dry-run (không gọi API) để kiểm tra ảnh & prompt cho Module 1
./scripts/digitize_a1.sh --units a1_u03,a1_u04,a1_u05,a1_u06 --dry-run

# Bước 3: Số hóa thực tế + Pass-2 kiểm định độc lập (--verify) + đồng bộ iOS App Bundle
./scripts/digitize_a1.sh --module a1_m03 --verify --register
./scripts/digitize_a1.sh --all-missing --verify --register

# Hoặc chạy riêng Pass-2 kiểm định độc lập & tự sửa cho các bài đã có JSON
./scripts/digitize_a1.sh --verify --module a1_m02 --dry-run
./scripts/digitize_a1.sh --verify --module a1_m02 --auto-fix

# Dùng model mạnh hơn cho các bài có ô chữ (VD: U6) hoặc layout dày
./scripts/digitize_a1.sh --units a1_u06 --model gemini-3.1-pro-preview --verify --register
```

---

## Mở rộng cho sách A2 · B1 · B2 sau này (Phase 6)

Khi có các file PDF mới, chỉ cần 3 bước (không phải sửa code pipeline):
1. Chép file PDF vào `books/` (ví dụ `books/Grammaire active A2.pdf`).
2. Cập nhật block `"a2"` trong [`scripts/pipeline/books_config.json`](books_config.json): đổi `"status": "ready"`, điền `pageOffset`, `lastUnitEndPage`, `cdTranscriptPages`, và cập nhật `sourcePage` thực tế trong `data/levels/a2/level.json`.
3. Chạy lại cùng CLI với `--level a2`:
   ```bash
   uv run --project scripts/pipeline python scripts/digitize_unit.py --level a2 --extract-transcripts
   uv run --project scripts/pipeline python scripts/digitize_unit.py --level a2 --all-missing --register
   ```
