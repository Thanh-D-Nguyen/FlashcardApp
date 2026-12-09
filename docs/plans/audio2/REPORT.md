# AUDIO2 + LAYOUT-MERGE

## Thay đổi

- Merge `layout-kanji` vào `FlashcardApp/main` ở `d80d77f`. Cây mã của merge trùng với `d00b855`.
- iOS dùng `AVPlayer` cho clip có URL hợp lệ và `AVSpeechSynthesizer` giọng `ja-JP` khi thiếu clip, tải lỗi hoặc quá 4 giây chưa sẵn sàng. Rời màn hình hoặc chọn loa khác sẽ dừng lần phát trước. Nút dùng các chuỗi vi/en/ja sẵn có trong catalog. Giữ UIKit/VIPER và các UUID, không đổi Realm.
- Bản ghi Kokoro `jf_alpha` của Kanji có một track đọc âm On, âm Kun và ví dụ. Nút **Nghe** trên đầu trang phát track đó. Chip On/Kun và loa từng từ dùng clip tương ứng khi API có clip, nếu thiếu thì đọc bằng giọng máy. ZIP Kanji không có audio riêng từng token. Từ vựng ưu tiên ví dụ gắn với mục từ từ API chi tiết, dùng tìm kiếm câu khi mục từ chưa có ví dụ gắn trực tiếp.
- Backend bổ sung `audioUrl` vào hàng cấp độ, chi tiết Kanji, ví dụ Kanji, từ vựng và ví dụ câu. `readingAudio` tiếp tục nhận clip riêng theo token. Vocab list, chi tiết và danh sách theo cấp độ trả `imageUrl`. Canonical headword và reading phải khớp manifest cho ảnh và clip từ, còn clip câu khớp nguyên văn câu. URL audio/ảnh trống khi không tìm thấy asset phù hợp.
- Hai route media dùng volume OCI đang có. MP3 hỗ trợ byte range, ETag và ghi công nguồn câu qua `/api/media/tts-audio/credits.json`. Ingest đọc ZIP, giới hạn kích thước, kiểm tra MP3/WebP và QC, xuất file nguyên tử, bỏ qua file giống hệt và báo lỗi khi file đích khác nội dung. Không cần migration hay ghi DB.

## Asset và chạy thử cục bộ

| Nguồn | Kết quả ingest |
| --- | --- |
| [`audio-kanji-full.zip`](https://drive.google.com/file/d/1jfAVLsjCnbZ5FwsZOINWV6tA_7aH1KuE/view) | 2.207 clip tổng hợp. |
| [`audio-vocab-full.zip`](https://drive.google.com/file/d/1nhDfQrJtmmKl05H9CzL9Pc9hXjtOsaO9/view) | 9.600 MP3 đầu vào. 9.182 khoá MP3 duy nhất, 96 clip thiếu khoá đọc an toàn, phần còn lại trùng khoá. Một file ghi công riêng, bao gồm metadata nguồn Tatoeba khi có. |
| [`vocab-core-20261208_complete.zip`](https://drive.google.com/file/d/1CWWYzZE-6u9cV48IVfigc_iqKNktwdEv/view) | Drive connector giới hạn 256 MiB, ZIP này 649.247.613 byte. Đã kiểm tra thay thế bằng ZIP ghép từ cả 48 gói thành phần gốc. 4.239 `PASS`, 530 `PASS_RETRY`, 31 `FLAGGED_REVIEW`. 4.768 ảnh có khoá duy nhất sau QC, một khoá trùng. |

Apply lại trên thư mục tạm báo `pending=0` cho các gói. Các số trên là số file đã kiểm tra và xuất cục bộ. Mức phủ API phụ thuộc các mục từ và câu có định danh khớp dữ liệu canonical. Ví dụ, trang 50 mục J4 trả ảnh và audio thật, đồng thời vẫn còn các ô chữ cho mục thiếu ảnh.

## Deploy và ingest cho coordinator

Chuẩn bị đủ ba ZIP trên máy điều phối. Backend CI yêu cầu mỗi thay đổi mã được sở hữu bởi task `CLOSED` theo `docs/engineering/ENGINEERING_POLICY.md` §16. Lane giữ nguyên harness và hồ sơ evidence. Coordinator cần hoàn tất gate đó trước khi push. Trên nhánh backend `main` đã chứa commit của lane và task đã đóng, chạy:

```bash
cd ~/Documents/Projects/nihongo-bjt
git push origin main
```

Workflow **CI** phải thành công cho SHA vừa push. Workflow **Deploy Oracle production** (`.github/workflows/deploy-oci.yml`) chạy tự động từ `workflow_run` của CI trên `main`. Xác nhận host đang phục vụ SHA đã duyệt trước khi ingest.

```bash
# Chạy trên máy coordinator có SSH alias kotobawork-prod và các ZIP trong thư mục này.
cd ~/Downloads
ssh kotobawork-prod 'install -d /srv/kotobawork/data/media/staging/audio2'
rsync -av --progress audio-kanji-full.zip audio-vocab-full.zip vocab-core-20261208_complete.zip \
  kotobawork-prod:/srv/kotobawork/data/media/staging/audio2/

ssh kotobawork-prod 'bash -s' <<'REMOTE'
set -euo pipefail
media=/srv/kotobawork/data/media
stage="$media/staging/audio2"
docker exec oci-api-1 /app/asset-ingest --help
for source in audio-kanji-full.zip audio-vocab-full.zip; do
  docker exec oci-api-1 /app/asset-ingest \
    --zip "$stage/$source" --target "$media/tts-audio"
done
docker exec oci-api-1 /app/asset-ingest \
  --zip "$stage/vocab-core-20261208_complete.zip" \
  --vocab-zip "$stage/audio-vocab-full.zip" --target "$media/vocab-illustrations"
REMOTE
```

Sau khi dry-run qua, lặp lại với `--apply`:

```bash
ssh kotobawork-prod 'bash -s' <<'REMOTE'
set -euo pipefail
media=/srv/kotobawork/data/media
stage="$media/staging/audio2"
for source in audio-kanji-full.zip audio-vocab-full.zip; do
  docker exec oci-api-1 /app/asset-ingest \
    --zip "$stage/$source" --target "$media/tts-audio" --apply
done
docker exec oci-api-1 /app/asset-ingest \
  --zip "$stage/vocab-core-20261208_complete.zip" \
  --vocab-zip "$stage/audio-vocab-full.zip" --target "$media/vocab-illustrations" --apply
REMOTE

curl -fsS https://kiokoto.com/health/ready
clip=$(curl -fsS 'https://kiokoto.com/api/levels/J4/kanji?limit=1' | jq -er '.[0].audioUrl')
curl -fsS -D - -o /dev/null -H 'Range: bytes=0-63' "$clip"
picture=$(curl -fsS 'https://kiokoto.com/api/levels/J4/vocabulary?limit=50' |
  jq -er 'map(select(.imageUrl != null))[0].imageUrl')
curl -fsS -D - -o /dev/null "$picture"
curl -fsS 'https://kiokoto.com/api/media/tts-audio/credits.json' | jq 'length'
```

Nếu package hoàn chỉnh dùng bố cục khác, tạo ZIP tương đương đã được kiểm thử từ 48 file `part_0001.zip`–`part_0048.zip` trong [thư mục packages](https://drive.google.com/drive/folders/1V0C6hxiRM826ttU3otx4FTnXxoTURLTk). Chạy đoạn sau tại thư mục chứa cả 48 phần và dùng file đầu ra trong hai lệnh ingest ảnh.

```bash
python3 - <<'PY'
from pathlib import Path
from zipfile import ZipFile, ZIP_STORED

parts = [Path(f"part_{i:04}.zip") for i in range(1, 49)]
with ZipFile("vocab-core-from-parts.zip", "x", ZIP_STORED) as combined:
    for part in parts:
        with ZipFile(part) as source:
            for name in source.namelist():
                combined.writestr(name, source.read(name))
PY
```

Đường dẫn dự phòng phải là `$stage/vocab-core-from-parts.zip`. Hai ZIP audio tải trực tiếp có SHA-256 lần lượt là `ee0cbac196bcb0d84e56d34359e4ef63c23c4b3b2ec15310cb22a604805d7af3` và `426a41f90b66fba219471a52452e5615249275c95494333b67a21cb722e83d69`. Lệnh production ở trên chỉ dành cho coordinator. Lane chưa push, deploy hoặc ghi dữ liệu production.

## Kiểm chứng

- Merge `d80d77f` build và qua 25 bài XCTest/XCUITest trong `/tmp/audio2-layout.xcresult` (24 HomePresenter và một hành trình đổi lưới/danh sách). Kiểm tra ảnh lưới J4 tiếng Việt, giao diện sáng, chữ Large trên iPhone 17 iOS 27.2. Ảnh mới ở `/tmp/audio2-shots/kanji-grid-after.png`.
- Suite cuối trên iPhone 17 đạt **126 test, 0 lỗi, 0 bỏ qua** trong `/tmp/audio2-verified.xcresult`, gồm 124 XCTest và hai XCUITest. `xcodebuildmcp simulator build` riêng cho scheme `FlashcardApp-Local` cũng thành công.
- Lưới/danh sách Vocab dùng cùng thumbnail đã có trong Grid Toggle. Ảnh thật tại `/tmp/audio2-shots/vocab-grid.png` và `/tmp/audio2-shots/vocab-list.png`. Log loopback ghi các request WebP trả 200. Simulator dùng API Go cục bộ và PostgreSQL local ở chế độ chỉ đọc cho dữ liệu chi tiết, asset và danh sách theo cấp độ. Riêng danh mục cấp độ `GET /api/levels` được chuyển tiếp đọc công khai qua Kiokoto vì bản sao local thiếu các bảng curriculum.
- Hành trình loa dùng Kanji 会 và từ どうも. Simulator gửi MP3 range và nhận 206 cho clip tổng hợp Kanji, từ ví dụ 会う, mục từ どうも và câu ví dụ đầu tiên của どうも. Hai chip On/Kun đã được bấm trên màn chi tiết. XCTest kiểm tra fallback ja-JP, timeout, lỗi tải và huỷ theo vòng đời. XCUITest quan sát thao tác và request, chưa đo âm lượng đầu ra.
- Go pass 25 bài cấp cao trên DB PostgreSQL loopback `audio2_verify_full`, gồm API detail, list/pagination, MP3, WebP, ghi công và idempotency. Đã áp dụng SQL migration canonical với search path `content,public` cho DB thử nghiệm. `go run ./cmd/route-contract -root ../.. -check` qua. API và CLI build thành công cho Linux ARM64.
- Rà soát độc lập phát hiện cần dừng loa khi rời chi tiết và giữ ghi công nguồn câu. Đã xử lý cả hai, kiểm tra lại chuyển từ chip giọng máy sang clip MP3 và chấp nhận ảnh `PASS_RETRY`. Xcode ghi cảnh báo khi kích hoạt hoặc kết thúc `AVAudioSession` đồng bộ trên main thread. Coverage chưa đo.

## Trạng thái bàn giao

- App `a666a82` và merge `d80d77f` trên `FlashcardApp/main` cục bộ. Backend `f24c3793` trên `nihongo-bjt/main` cục bộ.
- Kiểm tra CI chỉ đọc `node scripts/quality/harness/cli.mjs check --ci --base origin/main --head HEAD` trả `UNOWNED` cho 21 file backend vì chưa có task `CLOSED`. Harness và evidence giữ nguyên theo yêu cầu. Coordinator cần hoàn tất gate này rồi mới push/deploy.
- Connector trả 413 cho ZIP ảnh gốc. Trình duyệt không tìm thấy phiên Chrome đã đăng nhập có thể kết nối. Đã kiểm tra ingest với archive ghép từ đủ 48 phần gốc, gồm apply và apply lại. Exact ZIP hoàn chỉnh chưa được chạy trực tiếp.

**BLOCKED=backend-ci-closed-task**
