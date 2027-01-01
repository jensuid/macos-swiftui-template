# Panduan Implementasi — dari Spec sampai Aplikasi Berjalan

Panduan ini untuk pemilik project dan coding agent yang **sedang mulai dari spec saja** dan akan membangun aplikasi macOS 13+ memakai template ini. Pipeline build, CI, dan helper sudah disediakan; Anda tidak perlu membuatnya dari nol.

Prinsip utama:

- **Build, test, dan packaging hanya di CI** (GitHub Actions, runner macOS hosted).
- **MacBook 2012 (Ventura 13.7.8) hanya menjalankan artifact** untuk verifikasi runtime.
- Repo umumnya **publik**; privat hanya bila perlu.
- Target minimum **macOS 13**, universal **arm64 + x86_64**, **ad-hoc signed**, tanpa akun Apple Developer.

Referensi lengkap perintah dan troubleshooting ada di [agent-guide.md](agent-guide.md).

## 0. Peta alur

```text
Spec (docs/spec/*.md)
        ↓
Rencana implementasi + kriteria terima
        ↓
Satu irisan: kode + tes AppCore
        ↓  git push
CI: verify arm64 + verify x86_64 → package universal
        ↓  scripts/ci-macos.sh wait / logs
Artifact .zip
        ↓
MacBook Ventura 13: smoke test
        ↓
Irisan berikutnya / rilis
```

- **Skill** (`macos-swiftui-build`) memandu agent tentang aturan dan urutan loop.
- **Helper CI** (`scripts/ci-macos.sh`) dipakai untuk melihat status, menunggu, membaca log gagal, dan mengunduh artifact.

## 1. Prasyarat

1. **Spec sudah ada** dalam bentuk teks/Markdown (boleh dari dokumen terpisah, nanti disalin ke repo).
2. **GitHub CLI (`gh`)** terpasang dan login:
   ```bash
   gh auth login
   gh auth status
   ```
   Jika akan mendorong perubahan file workflow, tambahkan scope:
   ```bash
   gh auth refresh --scopes workflow
   ```
3. **DSH session dimulai di root repo** agar project skill `macos-swiftui-build` terdeteksi. Agent lain membaca `AGENTS.md` dan `docs/agent-guide.md`.
4. **MacBook Ventura 13** tersedia untuk smoke test artifact. Laptop ini tidak dipakai untuk build.
5. Untuk sandbox yang tidak bisa menulis `~/.cache/gh`, lihat bagian "Sandboxed agent shells" di [agent-guide.md](agent-guide.md).

## 2. Buat project dari template

1. **Siapkan spec** di repo, misalnya `docs/spec/mvp.md`. Struktur minimal:

   ```markdown
   # <Nama aplikasi/fitur>

   ## Tujuan
   ## Pengguna dan masalah
   ## Alur utama (MVP)
   ## Di luar cakupan
   ## Batasan teknis
   ## Kriteria selesai (bisa diuji)
   ```

   Untuk repo publik, jangan masukkan data rahasia ke spec.

2. **Buat repo dari template** (disarankan lewat GitHub CLI):

   ```bash
   gh repo create <akun>/<nama-app> --public --template jensuid/macos-swiftui-template
   git clone https://github.com/<akun>/<nama-app>.git
   cd <nama-app>
   ```

   - Bisa juga lewat tombol **Use this template** di GitHub, lalu clone.
   - Jika harus privat: ganti `--public` menjadi `--private`. Repo privat memakai kredit compute GitHub; batasi trigger CI dan jangan build di MacBook.

3. **Ganti placeholder nama** sebelum fitur pertama. Daftar lengkap ada di [README](../README.md#rename-the-placeholders); minimal:
   - `project.yml`: nama project, target, scheme, bundle ID (`com.example.macswiftuitemplate`), ukuran/versi.
   - `scripts/verify.sh`, `scripts/package.sh`, `scripts/ci-macos.sh`: nama project/scheme/app dan pola artifact.
   - `App/Sources/MacSwiftUITemplateApp.swift` dan nama file/struct `@main`.
   - `.github/workflows/ci.yml`: nama artifact.
   - README, docs, dan skill (nama artifact).

4. **Masukkan spec ke repo**:

   ```bash
   mkdir -p docs/spec
   # salin spec ke docs/spec/mvp.md (atau nama lain)
   ```

5. **Commit dan push** perubahan awal:

   ```bash
   git add -A
   git commit -m "Initial project from macOS SwiftUI template"
   git push -u origin main
   ```

   Ini memicu CI dan membuat repo "hidup". Template belum perlu diubah untuk fitur apa pun.

## 3. Ubah spec menjadi rencana (sebelum menulis kode)

Buka sesi DSH di root repo. Skill `macos-swiftui-build` akan ada di katalog; agent bisa memuatnya dengan tool `skill`. Minta agent **membuat rencana dulu**, bukan langsung menulis kode:

```text
Gunakan skill macos-swiftui-build. Baca docs/spec/mvp.md dan docs/architecture.md.

Buat rencana implementasi bertahap:
1. Ringkas tujuan dan kriteria selesai dari spec.
2. Pecah menjadi irisan vertikal kecil (maksimal 5-7 irisan), urutkan.
3. Untuk tiap irisan: file yang disentuh, tes yang ditambahkan, cara verifikasi, risiko.
4. Daftar hal yang belum jelas; tandai mana yang memblokir arsitektur.
Jangan menulis kode dulu.
```

Rencana yang baik harus menghasilkan file seperti `docs/plans/mvp.md` (atau `docs/implementation-plan.md`) yang memuat:

- ruang lingkup MVP dan yang **di luar cakupan**;
- arsitektur singkat (apa yang masuk `AppCore`, apa yang UI);
- definisi selesai per irisan;
- daftar keputusan yang menunggu pemilik.

Agent harus **berhenti dan bertanya** bila menemukan salah satu hal ini:

- spec membutuhkan target minimum di atas macOS 13;
- spec membutuhkan fitur yang butuh akun Apple berbayar (iCloud, Push, App Groups, Sign in with Apple, notarization/App Store);
- perlu mengubah workflow, signing, pin XcodeGen, runner image, atau bundle ID;
- perlu dependency berat atau perubahan arsitektur di luar spec;
- repo harus publik/privat atau ada biaya yang timbul.

Selain hal di atas, agent **tidak perlu bertanya ulang**; ikuti default template dan lanjutkan sesuai rencana.

## 4. Loop per irisan (langkah harian)

Untuk setiap irisan di rencana, minta agent bekerja dengan pola berikut:

1. **Baca** spec + rencana + file terkait.
2. **Implementasi**:
   - logika ke `Core/` dengan tes di `Core/Tests/AppCoreTests`;
   - SwiftUI/AppKit hanya di `App/Sources`;
   - perbarui dokumentasi/catatan status.
3. **Commit dan push** ke branch atau PR (atau main untuk project kecil):
   ```bash
   git add -A
   git commit -m "feat: <irisan>"
   git push
   ```
4. **Pantau CI** (helper, butuh `gh` yang sudah login):
   ```bash
   scripts/ci-macos.sh wait --timeout 900
   ```
   - exit `0`: sukses;
   - exit `1`: CI gagal;
   - exit `2`: timeout/error.
5. **Jika gagal**, ambil diagnosis ringkas dan path log lengkap:
   ```bash
   scripts/ci-macos.sh logs
   ```
   Perbaiki error pertama yang nyata, push lagi, ulangi. Jangan menebak-nebak; gunakan log.
6. **Jika sukses**, unduh artifact:
   ```bash
   scripts/ci-macos.sh artifact
   ```
   Perintah ini mencetak path zip universal untuk diuji di MacBook.
7. **Definisi selesai satu irisan**:
   - semua kriteria terima irisan terpenuhi;
   - tes `AppCore` lulus di CI (arm64 dan x86_64);
   - job `package` sukses dan artifact tersedia;
   - dokumentasi/status diperbarui;
   - jika irisan ini milestone atau rilis, smoke Ventura sudah dilakukan (lihat §5).

Catatan: CI saat ini menjalankan tes `AppCore` dan build app; belum ada target UI test. Uji alur UI utama dilakukan manual di MacBook.

## 5. Smoke test di MacBook Ventura 13

Lakukan setiap akhir milestone dan sebelum rilis. CI berjalan di macOS 26, bukan macOS 13.

1. Unduh artifact dari run (atau salin zip dari `scripts/ci-macos.sh artifact`).
2. Ekstrak, lalu pindahkan `MacSwiftUITemplate.app` ke `/Applications` (sesuaikan nama app setelah rename).
3. Klik kanan app → **Open** (macOS 13/14) atau **System Settings → Privacy & Security → Open Anyway** (macOS 15+).
4. Setelah pernah dibuka, buka dari Terminal:
   ```bash
   open -a "/Applications/MacSwiftUITemplate.app"
   ```
5. Jalankan alur utama, cek window, performa, dan crash.
6. Catat hasil (tanggal, commit/run, hasil) di `docs/` atau PR.
7. Jika gagal: lampirkan gejala, console log, dan commit; agent memperbaiki lalu ulangi.

Catatan terminal:

- `xapp` bukan perintah macOS.
- `xattr -dr com.apple.quarantine "/Applications/MacSwiftUITemplate.app"` hanya opsional dan perlu path app yang benar. Langkah Finder sudah cukup.

## 6. Rilis

Sebuah kandidat rilis dianggap siap bila:

- CI hijau pada commit yang akan dirilis (arm64, x86_64, package);
- artifact universal terverifikasi (CI memeriksa arsitektur, minimum OS 13.0, signature);
- smoke Ventura lulus;
- catatan rilis menautkan run CI/artifact dan hasil smoke.

Tidak ada notarization, Developer ID, App Store, atau entitlement berbayar. Distribusi internal menggunakan artifact ad-hoc; pengguna perlu langkah Gatekeeper seperti di §5.

## 7. Aturan yang tidak boleh dilanggar

- Build/test/package hanya di CI; jangan di Linux atau MacBook.
- Deployment target tetap 13.0 kecuali pemilik memutuskan lain.
- Artifact universal (arm64 + x86_64), ad-hoc, bukan notarized.
- Jangan pasang self-hosted runner di repo publik.
- Jangan commit token/secret.
- Jangan ubah workflow, signing, runner image, pin XcodeGen, bundle ID, atau target minimum tanpa persetujuan pemilik.
- `AppCore` tetap bebas SwiftUI/AppKit.

## 8. Troubleshooting ringkas

| Gejala | Perbaikan |
|---|---|
| `gh: command not found` | Pasang GitHub CLI dan `gh auth login` |
| CI tidak trigger | Pastikan push menyentuh branch dan workflow `.github/workflows/ci.yml` ada |
| `wait` timeout (exit 2) | Cek URL run; runner mungkin macet. Batalkan/rerun bila hang > beberapa menit |
| CI gagal | `scripts/ci-macos.sh logs`; perbaiki error pertama |
| Artifact tidak terunduh | Pastikan run selesai dan sukses |
| App tidak bisa dibuka | Klik kanan → Open sekali; cek `open -a`; pastikan path benar |
| Skill tidak muncul di DSH | Mulai sesi di root repo; cek frontmatter `SKILL.md`; mulai sesi baru |

## 9. Contoh prompt siap pakai

**Prompt 1 — mulai dari spec (buat rencana):**

```text
Gunakan skill macos-swiftui-build. Baca docs/spec/mvp.md.
Buat rencana implementasi bertahap dan kriteria terima untuk MVP.
Jangan menulis kode dulu. Jika ada batasan yang membutuhkan keputusan pemilik,
sebutkan secara eksplisit; selain itu ikuti default template.
```

**Prompt 2 — kerjakan satu irisan:**

```text
Gunakan skill macos-swiftui-build. Kerjakan irisan 1 dari docs/plans/mvp.md.
Implementasi, tambahkan tes AppCore, commit, push, lalu pantau CI dengan
scripts/ci-macos.sh wait --timeout 900. Jika gagal, gunakan scripts/ci-macos.sh logs,
perbaiki, dan ulangi sampai hijau. Jika sukses, laporkan run URL dan artifact.
```

**Prompt 3 — persiapan smoke Ventura:**

```text
Jalankan scripts/ci-macos.sh artifact dan berikan path zip artifact terbaru
beserta ringkasan run. Saya akan mengujinya di MacBook Ventura 13.7.8.
```

## 10. Checklist cepat

- [ ] Spec ada di `docs/spec/` dan memuat kriteria selesai.
- [ ] Project dibuat dari template; placeholder sudah diganti.
- [ ] Sesi agent dimulai di root repo; skill `macos-swiftui-build` termuat.
- [ ] Rencana + kriteria terima disetujui sebelum coding.
- [ ] Tiap irisan: kode, tes, push, CI hijau.
- [ ] Artifact diunduh dan diuji di Ventura 13 pada milestone/rilis.
- [ ] Catatan rilis menautkan run CI dan hasil smoke.
