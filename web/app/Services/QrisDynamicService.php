<?php

namespace App\Services;

use chillerlan\QRCode\Common\EccLevel;
use chillerlan\QRCode\Output\QRGdImagePNG;
use chillerlan\QRCode\Output\QRMarkupSVG;
use chillerlan\QRCode\QRCode;
use chillerlan\QRCode\QROptions;
use DomainException;

/**
 * Pengolah EMVCo QRIS Statis -> Dinamis & Parser Notifikasi E-Wallet Android Listener.
 *
 * Fitur:
 * 1. Ekstrak payload EMVCo QRIS dari file gambar (PNG/JPG/WebP) menggunakan chillerlan/php-qrcode.
 * 2. Parse nama & kota merchant otomatis (Tag 59 & Tag 60).
 * 3. Konversi QRIS statis (Tag 01 = 11) menjadi QRIS dinamis (Tag 01 = 12) + Tag 54 nominal eksak
 *    + hitung ulang checksum CRC-16/CCITT-FALSE (Tag 6304XXXX).
 * 4. Render SVG data URI untuk tampilan Web Portal tanpa library JS eksternal.
 * 5. Ekstrak nominal Rupiah dari teks notifikasi Android e-wallet / m-banking Indonesia.
 */
class QrisDynamicService
{
    /**
     * Membaca kode QR dari file gambar QRIS statis yang diunggah Admin.
     *
     * @return array{raw_payload: string, merchant_name: string, merchant_city: string}
     */
    public function decodeFromImage(string $filePath): array
    {
        if (! is_file($filePath) || ! is_readable($filePath)) {
            throw new DomainException('Berkas gambar QRIS tidak dapat dibaca.');
        }

        try {
            $result = (new QRCode())->readFromFile($filePath);
            $raw = trim((string) $result->data);
        } catch (\Throwable $e) {
            throw new DomainException('QR Code tidak terbaca pada gambar. Pastikan gambar QRIS jelas, tidak buram, dan tidak terpotong.');
        }

        return $this->validateAndExtractStaticQris($raw);
    }

    /**
     * Validasi payload EMVCo QRIS dan ekstrak Nama Merchant (Tag 59) serta Kota (Tag 60).
     *
     * @return array{raw_payload: string, merchant_name: string, merchant_city: string}
     */
    public function validateAndExtractStaticQris(string $raw): array
    {
        // Pertahankan spasi di dalam Tag 59 (Nama Merchant) & Tag 60 (Kota); hanya buang newline
        $clean = trim(preg_replace('/[\r\n]+/', '', $raw) ?? '');
        if (! str_starts_with($clean, '000201')) {
            throw new DomainException('QR Code bukan format standar EMVCo QRIS (harus diawali 000201).');
        }

        $tags = $this->parseTopLevelTlv($clean);
        if (! isset($tags['58']) || strtoupper($tags['58']) !== 'ID') {
            throw new DomainException('QR Code tidak dikenali sebagai QRIS Indonesia (Country Code ID).');
        }

        $merchantName = trim((string) ($tags['59'] ?? 'KP-SPAMS Tirta Tama'));
        $merchantCity = trim((string) ($tags['60'] ?? 'OKU'));

        return [
            'raw_payload' => $clean,
            'merchant_name' => $merchantName !== '' ? $merchantName : 'KP-SPAMS Tirta Tama',
            'merchant_city' => $merchantCity !== '' ? $merchantCity : 'OKU',
        ];
    }

    /**
     * Mengubah payload QRIS statis menjadi QRIS dinamis dengan nominal eksak (Tag 54)
     * dan checksum CRC-16/CCITT-FALSE yang valid.
     */
    public function convertStaticToDynamic(string $staticPayload, int $exactAmount): string
    {
        if ($exactAmount <= 0) {
            throw new DomainException('Nominal transaksi QRIS harus lebih besar dari Rp 0.');
        }

        $clean = trim($staticPayload);
        if (! str_starts_with($clean, '000201')) {
            throw new DomainException('Payload QRIS statis tidak valid.');
        }

        $orderedTags = $this->parseTopLevelTlvOrdered($clean);
        $amountStr = (string) $exactAmount;

        // Buang Tag 63 (CRC lama) & Tag 54 (nominal lama bila ada)
        $rebuilt = [];
        $hasTag01 = false;
        $insertedTag54 = false;

        foreach ($orderedTags as [$tag, $val]) {
            if ($tag === '63' || $tag === '54') {
                continue;
            }
            if ($tag === '01') {
                $hasTag01 = true;
                $rebuilt[] = ['01', '12']; // 12 = Dynamic QRIS
                continue;
            }
            // Sisipkan Tag 54 tepat setelah Tag 53 (Currency 360) atau sebelum Tag 58 (Country)
            if (! $insertedTag54 && in_array($tag, ['55', '56', '57', '58', '59'], true)) {
                $rebuilt[] = ['54', $amountStr];
                $insertedTag54 = true;
            }
            $rebuilt[] = [$tag, $val];
            if ($tag === '53' && ! $insertedTag54) {
                $rebuilt[] = ['54', $amountStr];
                $insertedTag54 = true;
            }
        }

        if (! $hasTag01) {
            array_splice($rebuilt, 1, 0, [['01', '12']]);
        }
        if (! $insertedTag54) {
            $rebuilt[] = ['54', $amountStr];
        }

        $body = '';
        foreach ($rebuilt as [$tag, $val]) {
            $len = str_pad((string) strlen($val), 2, '0', STR_PAD_LEFT);
            $body .= $tag . $len . $val;
        }

        $bodyWithCrcPrefix = $body . '6304';
        $crc = self::crc16CcittFalse($bodyWithCrcPrefix);

        return $bodyWithCrcPrefix . $crc;
    }

    /**
     * Render QRIS string menjadi SVG data URI (untuk Web Portal tanpa JS CDN).
     */
    public function renderSvgDataUri(string $qrisString): string
    {
        $options = new QROptions([
            'outputInterface' => QRMarkupSVG::class,
            'eccLevel' => EccLevel::M,
            'scale' => 6,
            'outputBase64' => true,
            'addQuietzone' => true,
            'quietzoneSize' => 2,
        ]);

        return (string) (new QRCode($options))->render($qrisString);
    }

    /**
     * Render QRIS string menjadi PNG biner (terutama untuk pengujian decode end-to-end).
     */
    public function renderPngBinary(string $qrisString): string
    {
        $options = new QROptions([
            'outputInterface' => QRGdImagePNG::class,
            'eccLevel' => EccLevel::M,
            'scale' => 8,
            'outputBase64' => false,
            'addQuietzone' => true,
            'quietzoneSize' => 4,
            'imageTransparent' => false,
        ]);

        return (string) (new QRCode($options))->render($qrisString);
    }

    /**
     * Checksum CRC-16/CCITT-FALSE sesuai spesifikasi EMVCo QRIS (poly 0x1021, init 0xFFFF).
     */
    public static function crc16CcittFalse(string $input): string
    {
        $crc = 0xFFFF;
        $len = strlen($input);
        for ($i = 0; $i < $len; $i++) {
            $crc ^= (ord($input[$i]) << 8);
            for ($b = 0; $b < 8; $b++) {
                if (($crc & 0x8000) !== 0) {
                    $crc = (($crc << 1) ^ 0x1021) & 0xFFFF;
                } else {
                    $crc = ($crc << 1) & 0xFFFF;
                }
            }
        }

        return strtoupper(str_pad(dechex($crc), 4, '0', STR_PAD_LEFT));
    }

    /**
     * Mengekstrak nominal Rupiah (integer) dari teks notifikasi Android e-wallet / m-banking Indonesia.
     * Contoh didukung:
     * - "Dana masuk Rp 50.147 dari QRIS"
     * - "Anda menerima pembayaran sebesar Rp50.147,00"
     * - "QRIS Payment Received IDR 50,147.00"
     * - "GoPay Merchant: +Rp 50.147"
     */
    public static function parseAmountFromNotification(?string $text, ?int $explicitAmount = null): ?int
    {
        if ($explicitAmount !== null && $explicitAmount > 0) {
            return $explicitAmount;
        }

        $haystack = trim((string) $text);
        if ($haystack === '') {
            return null;
        }

        // Prioritas 1: nominal dengan prefix Rp / IDR (paling akurat)
        if (preg_match('/(?:rp\.?|idr)\s*([0-9]{1,3}(?:[.,][0-9]{3})+|[0-9]{4,9})(?:[.,]00)?/iu', $haystack, $m)) {
            $digits = preg_replace('/\D+/', '', $m[1]) ?? '';
            $val = (int) $digits;
            if ($val >= 500) {
                return $val;
            }
        }

        // Prioritas 2: angka berformat ribuan (mis. 50.147 atau 125,342)
        if (preg_match('/\b([0-9]{1,3}(?:[.,][0-9]{3})+)\b/', $haystack, $m)) {
            $digits = preg_replace('/\D+/', '', $m[1]) ?? '';
            $val = (int) $digits;
            if ($val >= 500) {
                return $val;
            }
        }

        return null;
    }

    /**
     * Demo static QRIS EMVCo yang valid TLV & CRC-16 untuk mode simulasi/testing saat Admin belum mengunggah gambar QRIS.
     */
    public static function demoStaticQris(): string
    {
        $tlv = static fn (string $tag, string $val): string => $tag . str_pad((string) strlen($val), 2, '0', STR_PAD_LEFT) . $val;

        $tag26 = $tlv('00', 'ID.CO.QRIS.WWW')
            . $tlv('01', '936009143000000001')
            . $tlv('02', 'ID2026000000001')
            . $tlv('03', 'UMI');

        $tag51 = $tlv('00', 'ID.CO.QRIS.WWW')
            . $tlv('02', 'ID2026000000001')
            . $tlv('03', 'UMI');

        $body = $tlv('00', '01')
            . $tlv('01', '11')
            . $tlv('26', $tag26)
            . $tlv('51', $tag51)
            . $tlv('52', '4900')
            . $tlv('53', '360')
            . $tlv('58', 'ID')
            . $tlv('59', 'KP-SPAMS TIRTA TAMA')
            . $tlv('60', 'TANJUNG MAKMUR')
            . $tlv('61', '32191')
            . '6304';

        return $body . self::crc16CcittFalse($body);
    }

    /**
     * @return array<string, string>
     */
    private function parseTopLevelTlv(string $payload): array
    {
        $map = [];
        foreach ($this->parseTopLevelTlvOrdered($payload) as [$tag, $val]) {
            $map[$tag] = $val;
        }
        return $map;
    }

    /**
     * @return list<array{0: string, 1: string}>
     */
    private function parseTopLevelTlvOrdered(string $payload): array
    {
        $items = [];
        $pos = 0;
        $total = strlen($payload);

        while ($pos + 4 <= $total) {
            $tag = substr($payload, $pos, 2);
            $lenStr = substr($payload, $pos + 2, 2);
            if (! ctype_digit($lenStr)) {
                break;
            }
            $len = (int) $lenStr;
            $pos += 4;
            if ($pos + $len > $total) {
                break;
            }
            $val = substr($payload, $pos, $len);
            $pos += $len;
            $items[] = [$tag, $val];
        }

        return $items;
    }
}
