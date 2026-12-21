# Bản Thiết Kế Chi Tiết & Wireframe — iOS App MVP `Grammaire Active A1`

## 1. Tổng quan sản phẩm (Product Spec)

- **Tên ứng dụng**: **Grammaire Active A1**
- **Nền tảng**: iOS 17.0+ (Native **SwiftUI** + **SwiftData** + **AVFoundation TTS**, kiến trúc modular với Swift Package `GrammaireCore`).
- **Đối tượng mục tiêu**: Người mới bắt đầu học tiếng Pháp (trình độ A1 — đặc biệt tối ưu giải thích tiếng Việt, hỗ trợ gõ dấu tiếng Pháp và nghe phát âm không cần CD).
- **Trải nghiệm cốt lõi**: Học nhanh theo từng **Micro-session 5–10 phút** (Lý thuyết cô đọng + Bài tập tương tác + Phản hồi lỗi tiếng Việt + Ôn tập SRS).
- **Hoạt động Offline 100%**: Dữ liệu JSON bài học, bảng IPA, bảng chia động từ và giọng đọc `AVSpeechSynthesizer` (`fr-FR`) chạy trực tiếp trên thiết bị.

---

## 2. Kiến trúc Thông tin & Điều hướng (Navigation Map)

Ứng dụng sử dụng `TabView` 4 tab chuẩn iOS (HIG):

```
RootTabView
├── Tab 1: Parcours (Lộ trình 34 bài theo 5 Modules)
│   └── UnitDetailView (Thẻ lý thuyết + Bảng quy tắc + Attention! + Danh sách bài tập)
│       └── ExerciseSessionView (Chơi từng bài tập, thanh tiến độ, phản hồi tức thì, tổng kết XP)
├── Tab 2: Révision (Hàng đợi SRS — Ôn các câu hay sai theo thuật toán SM-2)
├── Tab 3: Outils (Công cụ tra cứu từ tr. 89–91)
│   ├── Segment 1: Les sons (Bảng IPA tương tác chạm-để-nghe)
│   └── Segment 2: Conjugaison (Bảng chia động từ + Quick Drill 10 câu)
└── Tab 4: Profil (Tiến độ tổng thể, XP, và Bảng Auto-évaluation 21 tiêu chí A1 — tr. 88)
```

---

## 3. Wireframes Chi Tiết (iPhone 15 / 16 Pro — 393×852 pt)

### Màn hình 1: Parcours (Lộ trình học)
```text
+---------------------------------------+
|  Grammaire Active A1        🔥 120 XP |
|  [======------------]  2 / 34 Unités  |
+---------------------------------------+
|  MODULE 1 · Les bases de la phrase    |
|  Nền tảng câu tiếng Pháp              |
|                                       |
|  +---------------------------------+  |
|  | [01] Le verbe être          ▶   |  |
|  | Động từ être (thì, là, ở)       |  |
|  | 8 bài tập · 10 phút · 🎧 Audio  |  |
|  | [████████░░░░] 5/8 hoàn thành   |  |
|  +---------------------------------+  |
|                                       |
|  +---------------------------------+  |
|  | [02] Les articles définis... ▶  |  |
|  | Mạo từ xác định và bất định     |  |
|  | 7 bài tập · 12 phút · 🎧 Audio  |  |
|  | [░░░░░░░░░░░░] Chưa học         |  |
|  +---------------------------------+  |
|                                       |
|  +---------------------------------+  |
|  | [03] Le féminin des...      🔒  |  |
|  | Giống cái của tính từ & danh từ |  |
|  | Sắp ra mắt (tr. 7)              |  |
|  +---------------------------------+  |
+---------------------------------------+
| [Parcours] [Révision] [Outils] [Profil]|
+---------------------------------------+
```

### Màn hình 2: UnitDetailView (Lý thuyết & Chọn bài tập)
```text
+---------------------------------------+
| < Parcours          UNITÉ 1 (tr. 3–4) |
+---------------------------------------+
|  Le verbe être                        |
|  Động từ être (thì, là, ở)            |
|                                       |
|  [ Lý thuyết ]   [ 8 Bài tập ]        |
|  ------------------------------------ |
|  +---------------------------------+  |
|  | Bảng chia động từ être     🔊   |  |
|  | 1ère | Je suis    | Nous sommes |  |
|  | 2ème | Tu es      | Vous êtes   |  |
|  | 3ème | Il/Elle est| Ils/Elles.. |  |
|  +---------------------------------+  |
|                                       |
|  +---------------------------------+  |
|  | 💡 Mẹo cho người Việt           |  |
|  | Sau être + nghề nghiệp KHÔNG    |  |
|  | dùng mạo từ: "Il est médecin" 🔊|  |
|  +---------------------------------+  |
|                                       |
|  [    Bắt đầu luyện tập (Ex 1)     ]  |
+---------------------------------------+
```

### Màn hình 3: ExerciseSessionView (Động cơ bài tập tương tác)
Ví dụ 3 dạng tương tác nổi bật trong MVP:

**A. Điền chỗ trống + Thanh dấu tiếng Pháp (`fill_in_blank` / `listening_fill_blank`)**
```text
+---------------------------------------+
| ✕   [========------]  3/6   ⭐ 10 XP  |
+---------------------------------------+
|  Complète les phrases suivantes.      |
|  Điền dạng chia đúng của động từ être |
|                                       |
|  (Nếu có audio:)                      |
|  [ 🔊 Nghe câu chuẩn ] [ 🐢 Chậm 0.7x ]|
|                                       |
|  +---------------------------------+  |
|  |  Vous  [  êtes____ ]  en retard.|  |
|  +---------------------------------+  |
|                                       |
|  Thanh dấu nhanh:                     |
|  [é] [è] [ê] [à] [ç] [ù] [ô] [œ] [’] |
|                                       |
|  +---------------------------------+  |
|  | ✅ Chính xác! (hoặc ⚠️ Thiếu dấu)|  |
|  | Giải thích: Vous + êtes (dấu mũ)|  |
|  | [         Câu tiếp theo        ]|  |
|  +---------------------------------+  |
+---------------------------------------+
```

**B. Xếp từ thành câu (`word_order` — U1 Ex 6)**
```text
+---------------------------------------+
|  Mets les mots dans le bon ordre      |
|  Sắp xếp các từ theo đúng trật tự câu |
|                                       |
|  Câu của bạn:                         |
|  +---------------------------------+  |
|  | [ils] [sont] [grands] [et] ...  |  |
|  +---------------------------------+  |
|                                       |
|  Từ gợi ý (chạm để chọn):             |
|  [ forts ]                            |
|                                       |
|  [ Kiểm tra ]   (sau đó mở 🔊 Nghe)   |
+---------------------------------------+
```

**C. Ô chữ tương tác (`crossword_grid` — U1 Ex 7)**
```text
+---------------------------------------+
|  Complète la grille (verbe être)      |
|                                       |
|        [S]                            |
|     [S][O][M][M][E][S]                |
|        [N]         [U]                |
|     [Ê][T][E][S]   [I]                |
|                 [E][S]                |
|                 [S]                   |
|                 [T]                   |
|                                       |
|  Gợi ý đang chọn: → Hàng 2: Nous ___  |
|  [é] [è] [ê] [Kiểm tra toàn bảng]     |
+---------------------------------------+
```

### Màn hình 4: Outils (IPA Soundboard + Conjugaison) & Profil (Auto-évaluation)
- **Outils → Les sons**: Lưới thẻ âm IPA (`[y]`, `[ɑ̃]`, `[ʀ]`...). Chạm vào từng thẻ hoặc từng từ ví dụ để nghe `AVSpeechSynthesizer` đọc giọng Pháp và hiện mẹo phát âm cho người Việt.
- **Outils → Conjugaison**: Thanh tìm kiếm động từ → xem bảng *Indicatif Présent* + *Impératif* (chạm từng dòng để nghe) + chế độ **Luyện nhanh (Quick Drill)** hỏi ngẫu nhiên đại từ + động từ.
- **Profil → Auto-évaluation**: Danh sách 21 kỹ năng *"Je sais..."* (tr. 88) với bộ chọn 3 nút **Pas encore / Souvent / Toujours** (lưu bền vững bằng SwiftData) và thanh % sẵn sàng thi DELF A1.

---

## 4. Kiến trúc Kỹ thuật iOS (Clean Modular Architecture)

```text
ios/
├── Package.swift                        # Swift 6 Package cho GrammaireCore (test được trực tiếp qua CLI)
├── Sources/GrammaireCore/
│   ├── Models/
│   │   ├── CurriculumModels.swift       # Module, UnitIndex, AutoEvaluationCriterion, IPA, Conjugation
│   │   └── UnitModels.swift             # GrammarUnit, GrammarLesson, Exercise, ExercisePayload (Codable)
│   ├── Engine/
│   │   ├── AnswerEvaluator.swift        # Chuẩn hóa chuỗi Pháp, chấm 3 mức (correct / accentWarning / incorrect)
│   │   ├── SRSEngine.swift              # Thuật toán SM-2 tính ngày ôn tập tiếp theo
│   │   └── ContentLoader.swift          # Load & validate JSON từ Bundle hoặc thư mục data/
├── Tests/GrammaireCoreTests/            # Unit test xác thực giải mã U1, U2, chấm điểm, ô chữ & SRS
└── GrammaireActive/                     # Ứng dụng SwiftUI iOS 17+ (hỗ trợ A1–B2) sẵn sàng mở bằng Xcode
    ├── project.yml                      # Cấu hình XcodeGen
    ├── GrammaireActive.xcodeproj/       # File Xcode project đã tạo sẵn
    └── App/
        ├── GrammaireActiveApp.swift
        ├── Persistence/ProgressModels.swift
        ├── Services/SpeechService.swift
        ├── Services/CurriculumStore.swift
        └── Views/ (Roadmap, Exercises, Review, Toolbox, Profile)
```

### Design System (Visual Identity)
- **Màu chủ đạo**: French Navy (`#1E3A8A`), Bordeaux Accent (`#9F1239` — lấy cảm hứng từ dải màu đỏ đô & xanh pastel đặc trưng của bìa và tiêu đề *UNITÉ* trong sách *Grammaire active A1*!), Slate Ice (`#EFF6FF`) cho khung bảng ngữ pháp.
- **Phản hồi trạng thái**: Xanh lá (`#15803D`) khi đúng, Vàng cam (`#D97706`) khi đúng từ nhưng thiếu dấu tiếng Pháp, Đỏ (`#DC2626`) khi sai.
- **Typography**: System Rounded cho badge/XP/nút bài tập, System Clean hỗ trợ đầy đủ ký tự dấu Pháp (`é, è, ê, ç, œ`) và ký hiệu phiên âm IPA.
