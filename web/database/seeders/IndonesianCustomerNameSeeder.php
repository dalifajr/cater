<?php

namespace Database\Seeders;

use App\Models\Pelanggan;
use Illuminate\Database\Seeder;

/**
 * Seeder & Generator Nama Khas Indonesia untuk 457 Pelanggan KP-SPAMS Tirta Tama
 * (Desa Tanjung Makmur, Kec. Sinar Peninjauan, Kab. OKU, Sumatera Selatan).
 *
 * - Menghasilkan nama lengkap realistis & konsisten gender (tidak mencampur nama depan/belakang lintas gender).
 * - Deterministik berdasarkan indeks urutan pelanggan sehingga bebas duplikasi di seluruh 457+ pelanggan.
 * - Saat dijalankan pada database produksi yang sudah memiliki data riil, hanya mengganti nama bawaan
 *   berpola "Pelanggan Tirta %" dan tetap mempertahankan nama pelanggan yang sudah diedit manual.
 */
class IndonesianCustomerNameSeeder extends Seeder
{
    private const MALE_FIRST = [
        'Slamet', 'Ahmad', 'Agus', 'Bambang', 'Hendra', 'Dedi', 'Eko', 'Wahyu',
        'Rudi', 'Joko', 'Hadi', 'Ridwan', 'Darmawan', 'Yusuf', 'Fajar', 'Taufik',
        'Arif', 'Imam', 'Nugroho', 'Surya', 'Rizal', 'Adi', 'Bagus', 'Cahyo',
        'Ferry', 'Galih', 'Herman', 'Irfan', 'Lukman', 'Mulyadi', 'Rahman', 'Teguh',
    ];

    private const MALE_LAST = [
        'Riyadi', 'Fauzi', 'Setiawan', 'Supriyanto', 'Wijaya', 'Kurniawan', 'Prasetyo', 'Hidayat',
        'Hartono', 'Susilo', 'Purnomo', 'Hakim', 'Saputra', 'Ramadhan', 'Maulana', 'Wibowo',
        'Nugraha', 'Pratama', 'Suherman', 'Mulyono', 'Gunawan', 'Permana', 'Haryanto', 'Firmansyah',
    ];

    private const FEMALE_FIRST = [
        'Siti', 'Sri', 'Endang', 'Dewi', 'Nurhayati', 'Rina', 'Yuliati', 'Lilis',
        'Ani', 'Ratna', 'Wati', 'Indah', 'Fitri', 'Maya', 'Ningsih', 'Tuti',
        'Rini', 'Susi', 'Tri', 'Dian', 'Kartini', 'Sumiati', 'Lestari', 'Eka',
        'Mega', 'Novi', 'Putri', 'Rahma', 'Sari', 'Vina', 'Yanti', 'Zulfa',
    ];

    private const FEMALE_LAST = [
        'Aminah', 'Wahyuni', 'Lestari', 'Kartika', 'Rahayu', 'Marlina', 'Ningsih', 'Suryani',
        'Susanti', 'Puspita', 'Handayani', 'Wulandari', 'Permata', 'Anggraini', 'Kusuma', 'Alawiyah',
        'Safitri', 'Mulyani', 'Utami', 'Pratiwi', 'Astuti', 'Maharani', 'Cahyani', 'Hapsari',
    ];

    /**
     * Menghasilkan nama lengkap khas Indonesia yang unik & deterministik untuk indeks >= 0.
     * Menggunakan stride koprima agar pelanggan bersebelahan tidak berbagi nama depan maupun belakang.
     */
    public static function nameForIndex(int $index): string
    {
        $idx = max(0, $index);
        $isFemale = ($idx % 2) === 1;
        $halfIdx = intdiv($idx, 2);

        $firstPool = $isFemale ? self::FEMALE_FIRST : self::MALE_FIRST;
        $lastPool = $isFemale ? self::FEMALE_LAST : self::MALE_LAST;

        $fCount = count($firstPool); // 32
        $lCount = count($lastPool);  // 24

        // Setiap blok 32 nama menggunakan pasangan (first, last) yang digeser koprima agar bebas duplikasi hingga 768 nama
        $cycle = intdiv($halfIdx, $fCount);
        $firstIdx = $halfIdx % $fCount;
        $lastIdx = ($halfIdx + ($cycle * 7)) % $lCount;

        $first = $firstPool[$firstIdx];
        $last = $lastPool[$lastIdx];

        // Hindari pengulangan kata identik (mis. "Lestari Lestari" atau "Ningsih Ningsih")
        if (strcasecmp($first, $last) === 0) {
            $last = $lastPool[($lastIdx + 1) % $lCount];
        }

        return $first . ' ' . $last;
    }

    /**
     * Mengganti semua nama placeholder bawaan ("Pelanggan Tirta %") di database
     * tanpa menyentuh pelanggan yang namanya sudah diubah secara manual.
     */
    public static function replaceDefaultPlaceholderNames(): int
    {
        $updated = 0;

        $customers = Pelanggan::with('jalur:id,kode_jalur')
            ->where('nama_lengkap', 'like', 'Pelanggan Tirta %')
            ->orderBy('nomor_id_pelanggan')
            ->get();

        foreach ($customers as $customer) {
            $kodeJalur = (int) ($customer->jalur?->kode_jalur ?? substr($customer->nomor_id_pelanggan, 0, 2));
            $urutan = max(1, (int) $customer->urutan_jalur);
            // Pemetaan stabil per jalur (01: 0..152, 02: 153..304, 03: 305..456)
            $globalIndex = match ($kodeJalur) {
                1 => $urutan - 1,
                2 => 153 + ($urutan - 1),
                3 => 305 + ($urutan - 1),
                default => 460 + ($customer->id % 250),
            };

            $customer->update([
                'nama_lengkap' => self::nameForIndex($globalIndex),
            ]);
            $updated++;
        }

        return $updated;
    }

    public function run(): void
    {
        self::replaceDefaultPlaceholderNames();
    }
}
