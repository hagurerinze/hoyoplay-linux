# HoYoPlay di Linux (wrapper Wine)

Bikin launcher **HoYoPlay** (Genshin Impact, Honkai: Star Rail, Zenless Zone Zero,
Honkai Impact 3rd) jalan rapi di Linux lewat Wine — lengkap dengan command,
ikon, dan entri menu, tanpa harus buka terminal tiap main.

> **Jujur dulu:** ini bukan port native dan bukan emulator. HoYoPlay tetap
> `HYP.exe` yang dijalankan Wine. Yang dibungkus di sini adalah *pengalaman
> pakainya*: prefix yang konsisten, mapping drive, path otomatis, single
> instance, log, dan integrasi desktop. HoYoverse tidak mendukung Linux secara
> resmi — baca bagian [Anti-cheat & risiko](#anti-cheat--risiko).

---

## Yang dibutuhin

Ada dua kondisi, beda kebutuhannya:

| Kondisi | Yang perlu disiapkan |
|---|---|
| **HoYoPlay sudah ada** (hasil install Wine/Lutris/Proton) | Wine, `python3`, `imagemagick`. Lalu jalankan `./install.sh` — selesai. |
| **Belum ada HoYoPlay** | Semua di bawah + `winetricks`. Installer resminya sudah dibundel di `installers/` — tinggal `./install.sh --fresh`. |

### Wajib

| Kebutuhan | Buat apa | Arch/CachyOS |
|---|---|---|
| **Wine 64-bit** (disarankan ≥ 10) | jalanin `HYP.exe` | `sudo pacman -S wine wine-mono wine-gecko` |
| **wine-mono + wine-gecko** | tanpa ini muncul popup "install Mono/Gecko" terus | ikut paket di atas |
| **Python 3** | `tools/extract-pe-icon.py` (ambil ikon dari exe) | `sudo pacman -S python` |
| **ImageMagick** | konversi `.ico` → PNG untuk ikon menu | `sudo pacman -S imagemagick` |
| **Driver GPU** (OpenGL + Vulkan) | render UI CEF & game | `mesa`/`vulkan-radeon` (AMD), `nvidia-utils` (NVIDIA) |
| **Ruang disk** | launcher + cache ± 1–2 GB, tiap game 60–150 GB | di partisi tempat `D:` diarahkan |

Distro lain (nama paket bisa beda):

```bash
# Debian/Ubuntu
sudo apt install wine64 wine64-tools python3 imagemagick mesa-vulkan-drivers

# Fedora
sudo dnf install wine wine-mono wine-gecko python3 ImageMagick mesa-vulkan-drivers
```

Cek cepat sebelum mulai:

```bash
wine --version                 # harus keluar, mis. wine-11.x
python3 --version
magick -version >/dev/null && echo "imagemagick ok"
vulkaninfo --summary | head    # driver Vulkan kebaca
```

### Kalau install dari nol (`--fresh`)

| Kebutuhan | Keterangan |
|---|---|
| **`winetricks`** | dipakai buat `vcrun2022` (runtime Visual C++ yang dibutuhkan launcher). Arch: `sudo pacman -S winetricks` |
| **Installer HoYoPlay** | **sudah dibundel**: `installers/HoYoPlay_install_ua_5b453969229c.exe` (HoYoPlay 1.20.1.392, ±195 MB, ditandatangani Cognosphere). Pakai `--installer FILE` kalau mau exe lain / lebih baru. Unduh versi terbaru dari <https://hoyoplay.hoyoverse.com/> kalau perlu |
| **Update ke versi terbaru** | tidak perlu installer baru: launcher bawaan langsung self-update saat pertama dibuka |
| **Folder `~/Games`** | dipakai sebagai `D:` di prefix baru; game akan ada di `~/Games/Genshin Impact game` dll. |
| **Koneksi stabil** | download game belasan–ratusan GB |

### Opsional

| Paket | Fungsi |
|---|---|
| `mangohud` | overlay FPS/CPU/GPU (`hoyoplay --mangohud`) |
| `gamescope` | fullscreen/compositor (`hoyoplay --gamescope`) |
| `libnotify` | notifikasi desktop (`notify-send`) |
| `winetricks` + DXVK | alternatif renderer d3d11 kalau game bermasalah (lihat troubleshooting) |

### Yang **tidak** perlu

- Steam/Proton, Lutris, Heroic — tidak wajib. Kalau sudah punya prefix dari situ,
  `install.sh` bisa mendeteksinya.
- Wine staging/tkg — paket `wine` biasa sudah cukup; versi lain opsional.
- Akses root setelah instalasi selesai — `hoyoplay` jalan sebagai user biasa.

## Instalasi

`install.sh` **bukan** installer HoYoPlay — dia yang memasang command, ikon, dan
entri menu di atas instalasi Wine yang sudah ada. HoYoPlay-nya sendiri tetap
di-install lewat Wine (atau lewat `--fresh`).

### A. HoYoPlay sudah ada / sudah pernah di-install

```bash
./install.sh                                    # deteksi otomatis
./install.sh --prefix ~/.wine --game-dir /mnt/data/HoYoPlay   # kalau lokasi non-standar
./install.sh --no-desktop                        # command saja, tanpa menu
```

Prefix dipilih dengan membaca `"InstallPath"` di `user.reg`, jadi tidak perlu
tahu prefix mana yang dipakai saat install — selama prefix itu masih ada.

### B. Belum ada HoYoPlay (dari nol)

```bash
./install.sh --fresh
```

Installer HoYoPlay **sudah dibundel** di `installers/HoYoPlay_install_ua_5b453969229c.exe`
(HoYoPlay 1.20.1.392, ±195 MB, ditandatangani Cognosphere), jadi script langsung
memakainya — nggak perlu unduh apa-apa lagi. Kalau mau pakai exe lain:

```bash
./install.sh --fresh --installer ~/Downloads/hyp_global_setup_1.0.5.exe
```

Yang terjadi:

1. Prefix baru dibuat di `~/Games/HoYoPlay-wine`.
2. `D:` di prefix itu diarahkan ke `~/Games` (biar `D:\HoYoPlay` konsisten).
3. `winetricks vcrun2022` dipasang.
4. Checksum installer dicek terhadap `installers/SHA256SUMS`.
5. Installer HoYoPlay terbuka. Disarankan pilih **Custom Installation** →
   `D:\HoYoPlay`. (Quick Installation juga boleh — foldernya dideteksi otomatis
   setelah selesai.)
6. Setelah installer selesai, script lanjut mendeteksi dan memasang menu.

Soal versi: installer bawaan memang bukan yang paling baru selamanya, tapi
begitu launcher dibuka (`launcher.exe`), HoYoPlay **self-update sendiri** ke
versi terbaru. Jadi installer di repo cukup jadi bootstrap; update launcher
tetap jalan normal. Installer ini sudah dicoba di Wine 11.23: jendela
"HoYoPlay Install Program" muncul dan jalan normal.

Kalau installer dipilih ke folder lain, atau dijalankan manual
(`WINEPREFIX=~/Games/HoYoPlay-wine wine hyp_global_setup_*.exe`), tinggal
selesaikan dengan:

```bash
./install.sh --prefix ~/Games/HoYoPlay-wine --game-dir ~/Games/HoYoPlay
```

`--fresh` tanpa `--installer` dan tanpa file di `installers/` juga boleh: script
cuma menyiapkan prefix + mapping `D:` + vcrun2022 lalu berhenti, jadi installer
bisa dijalankan kapan saja setelahnya.

---

## Status di mesin ini

Sudah dipasang dan terdeteksi otomatis:

| Item | Nilai |
|---|---|
| Instalasi HoYoPlay | `/mnt/data/HoYoPlay` |
| Prefix Wine | `~/.wine` (prefix yang sama dengan instalasi yang sudah jalan) |
| Mapping drive | `D:` → `/mnt/data` |
| Command | `~/.local/bin/hoyoplay` |
| Config | `~/.config/hoyoplay-wine/config.conf` |
| Log | `~/.local/state/hoyoplay/hoyoplay.log` |
| Game (Genshin) | `/mnt/data/Genshin Impact game` (152 GB) |
| Menu | HoYoPlay, Genshin Impact |

Konfigurasi terdeteksi dari registry prefix (`"InstallPath"="D:/HoYoPlay"`),
jadi launcher tetap menemukan game-nya tanpa setting manual.

## Pakai

```bash
hoyoplay                      # buka launcher
hoyoplay --game hk4e_global   # langsung ke tab Genshin
hoyoplay --status             # cek jalan/tidak + memori + log terakhir
hoyoplay --restart            # tutup lalu buka lagi (kalau nge-hang)
hoyoplay --kill               # matikan launcher + semua helper-nya
hoyoplay --logs               # lihat log
hoyoplay --print              # dry-run: lihat perintah Wine yang dipakai
hoyoplay --config             # edit config
```

Opsi lain: `--direct` (jalankan `HYP.exe`, lewati self-updater), `--mangohud`
(MangoHud untuk game yang diluncurkan), `--gamescope`, `--debug` (WINEDEBUG
verbose), `--wait` (foreground), `-- ARG...` (argumen tambahan ke launcher).

Game ID: `hk4e_global` (Genshin), `hkrpg_global` (Star Rail), `nap_global` (ZZZ),
`bh3_global` (HI3).

Kalau `~/.local/bin` belum masuk `PATH`:

```fish
# fish
fish_add_path ~/.local/bin
```

## Cara kerjanya

1. **Prefix**: semua jalan di prefix Wine yang sudah ada (`~/.wine`). Prefix
   dipilih dengan mencari `"InstallPath"` di `user.reg`, bukan ditebak.
2. **Drive**: `D:` di prefix harus menunjuk `/mnt/data` karena HoYoPlay
   menyimpan path game sebagai `D:/...`. Wrapper mengecek ini setiap start dan
   membuat symlink-nya kalau hilang.
3. **Exe**: default `launcher.exe` (memeriksa update sendiri lalu membuka
   `HYP.exe` versi terbaru). `--direct` untuk melewati updater.
4. **Detach**: proses dijalankan dengan `setsid` supaya tidak ikut mati saat
   terminal/menu ditutup, output masuk log.
5. **Single instance**: kalau `HYP.exe` sudah jalan di prefix yang sama,
   launcher kedua tidak dibuat (cuma notifikasi).

## Troubleshooting

**Launcher blank / hitam / lambat, log CEF bilang `GL is disabled`**
HoYoPlay pakai CEF (Chromium). Di Wine, GPU process CEF sering jatuh ke
software rendering; UI tetap tampil tapi makan CPU. Yang bisa dicoba:

- `hoyoplay --restart` (kadang GPU process cuma macet).
- Pastikan driver Vulkan/OpenGL sehat: `vulkaninfo --summary`, `glxinfo -B`.
- Coba `hoyoplay --debug` lalu lihat `~/.local/state/hoyoplay/hoyoplay.log`
  dan `.../Cognosphere/HYP/1_0/logs/launcher.log` di dalam prefix.
- Ganti versi Wine (mis. `wine-staging`, `wine-tkg`, atau Proton-GE lewat
  Lutris/umu) — isi `HYP_WINE=/path/ke/wine` di config.

**Masuk Safe Mode / `HYSafeMode.exe` muncul terus**
Itu crash handler HoYoPlay. Biasanya karena instance lama masih hidup atau
prefix "kotor". Coba `hoyoplay --kill`, tunggu 5 detik, lalu `hoyoplay`.

**Launcher bilang game belum terinstall**
Mapping drive berubah. Cek `ls -l ~/.wine/dosdevices/d:` harus ke `/mnt/data`,
dan `HYP_DIR`/`HYP_DRIVE_TARGET` di config cocok.

**Game tidak mau jalan / crash setelah klik "Start"**
Launcher cuma pintu masuk; eksekusi game tetap Wine. Untuk performa d3d11,
opsional pasang DXVK di prefix itu:

```bash
WINEPREFIX=~/.wine winetricks dxvk
```

Catat: ini mengubah prefix yang sedang dipakai — kalau ragu, backup dulu
(`cp -a ~/.wine ~/.wine.bak`).

**Ukuran UI kegedean/kekecilan (HiDPI)**
`WINEPREFIX=~/.wine winecfg` → tab Graphics → sesuaikan DPI (mis. 120/144).

**Matiin semuanya termasuk sisa proses Wine**
`hoyoplay --kill` hanya menyentuh proses HoYoPlay di prefix itu. Kalau masih
bandel: `WINEPREFIX=~/.wine wineserver -k` (memaksa semua app Wine di prefix
tersebut tutup).

## Anti-cheat & risiko

- HoYoPlay + game-nya jalan di Wine karena anti-cheat kernel mereka tidak bisa
  load di Linux. Tidak ada dukungan resmi, dan ToS HoYoverse tidak menjamin
  Linux. Risiko akun ditanggung sendiri — ini sama seperti semua setup
  Wine/Proton komunitas.
- Jangan pakai trainer/mod/cheat apa pun. Itu yang bikin kena ban, bukan Wine.
- Update launcher/game bisa tiba-tiba merusak kompatibilitas. Kalau habis
  update jadi bermasalah, coba `hoyoplay --kill`, cek log, atau ganti versi Wine.

## Uninstall

```bash
./uninstall.sh           # hapus command, ikon, entri menu (prefix & game aman)
./uninstall.sh --purge   # + hapus config dan log
```

Prefix Wine dan folder game **tidak** dihapus. Kalau mau bersih total:
`rm -rf /mnt/data/HoYoPlay "/mnt/data/Genshin Impact game"`, lalu hapus
prefix-nya kalau memang tidak dipakai hal lain.

## Isi folder

```
hoyoplay-linux/
├── bin/hoyoplay              # command utama (wrapper)
├── install.sh                # pasang ke desktop (auto-deteksi prefix)
├── uninstall.sh              # copot integrasi
├── tools/extract-pe-icon.py  # ambil ikon 256px dari HYP.exe/launcher.exe
├── installers/
│   ├── HoYoPlay_install_ua_5b453969229c.exe   # installer resmi (HoYoPlay 1.20.1.392, ±195 MB)
│   └── SHA256SUMS            # checksum installer (dicek otomatis saat --fresh)
└── README.md
```
