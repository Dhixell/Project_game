# Rooftop Escape — Godot 4 Prototype

Game 2D Endless Runner + Parkour, Pixel Art, Side Scrolling. Prototipe ini berisi:
- Automatic run (lingkungan bergerak)
- Jump dengan Space
- **Manual Vault dengan Space saat peti/kotak (crate) mendekati pemain**
- Slide (S atau panah bawah) untuk melewati barrier
- Rintangan: ventilasi, barrier, peti/kotak, dan celah atap
- Koin, skor jarak, dan high score lokal
- Security Drone yang mengejar dan dapat menangkap pemain
- Pilihan Easy / Medium / Hard (tombol 1/2/3 di menu)
- Pause (Esc), Game Over, restart

## Cara menjalankan
1. Ekstrak ZIP.
2. Buka Godot 4.
3. Pilih **Import** dan pilih `project.godot` di folder `rooftop_escape`.
4. Buka project lalu tekan **F6** atau **F5** untuk menjalankan.

## Kontrol
- Space: Jump; jika peti/kotak berada dekat pemain (muncul indikator `VAULT! [SPACE]`), Space melakukan Manual Vault
- S / panah bawah: Slide untuk melewati barrier (atau fast-fall saat di udara)
- M: Mute / Unmute musik (pengaturan tersimpan otomatis)
- Esc: Pause / Resume; dari Game Over kembali ke menu
- Q: Kembali ke menu saat game di-pause
- Enter / klik: Mulai atau restart
- 1 / 2 / 3 di menu: Easy / Medium / Hard

## Catatan
Vault hanya aktif ketika pemain menekan Space pada waktu yang tepat saat crate mendekat. Menyentuh crate tanpa melakukan Vault tetap berbahaya. Barrier tetap dilewati dengan Slide. Celah atap dan Security Drone tetap berbahaya.
Proyek ini belum dapat dijalankan dengan executable Godot di lingkungan pembuatannya; jalankan di Godot 4 untuk pengujian langsung.
