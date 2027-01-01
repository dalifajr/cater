<!DOCTYPE html>
<html lang="id">
<head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
    <title>Isi Nomor WhatsApp Pelanggan | KP-SPAMS Tirta Tama</title>
    <meta name="theme-color" content="#0b67c2">
    <link rel="icon" type="image/png" href="{{ asset('favicon.png') }}">
    <link rel="preconnect" href="https://fonts.googleapis.com">
    <link rel="preconnect" href="https://fonts.gstatic.com" crossorigin>
    <link href="https://fonts.googleapis.com/css2?family=Plus+Jakarta+Sans:wght@400;500;600;700;800&display=swap" rel="stylesheet">
    <style>
        :root {
            --primary: #0b67c2;
            --primary-dark: #09529c;
            --primary-soft: #e8f3ff;
            --bg: #f1f6fb;
            --surface: #ffffff;
            --text: #0f2537;
            --muted: #587085;
            --border: #d6e3ef;
            --success: #15803d;
            --success-soft: #dcfce7;
            --danger: #b91c1c;
            --danger-soft: #fee2e2;
        }
        * { box-sizing: border-box; }
        body {
            margin: 0;
            font-family: 'Plus Jakarta Sans', system-ui, -apple-system, sans-serif;
            background: var(--bg);
            color: var(--text);
            min-height: 100vh;
            -webkit-font-smoothing: antialiased;
        }
        .hero {
            background: linear-gradient(155deg, #0b67c2 0%, #09509a 100%);
            color: #fff;
            padding: 26px 20px 56px;
            border-bottom-left-radius: 28px;
            border-bottom-right-radius: 28px;
        }
        .hero-inner {
            max-width: 520px;
            margin: 0 auto;
            display: flex;
            align-items: center;
            gap: 14px;
        }
        .hero-logo {
            width: 48px;
            height: 48px;
            border-radius: 14px;
            background: #fff;
            padding: 4px;
            object-fit: contain;
            flex-shrink: 0;
        }
        .hero h1 {
            margin: 0;
            font-size: 1.2rem;
            font-weight: 800;
            line-height: 1.25;
        }
        .hero p {
            margin: 4px 0 0;
            font-size: 0.82rem;
            opacity: 0.88;
        }
        .container {
            max-width: 520px;
            margin: -36px auto 32px;
            padding: 0 16px;
        }
        .card {
            background: var(--surface);
            border: 1px solid var(--border);
            border-radius: 20px;
            padding: 20px;
            margin-bottom: 14px;
        }
        .progress-row {
            display: flex;
            justify-content: space-between;
            align-items: center;
            font-size: 0.8rem;
            color: var(--muted);
            margin-bottom: 8px;
            font-weight: 600;
        }
        .progress-row strong { color: var(--text); }
        .progress-bar {
            height: 8px;
            border-radius: 999px;
            background: #e2edf7;
            overflow: hidden;
        }
        .progress-fill {
            height: 100%;
            background: var(--primary);
            border-radius: 999px;
            transition: width 0.35s ease;
        }
        label {
            display: block;
            font-size: 0.84rem;
            font-weight: 700;
            margin-bottom: 8px;
            color: var(--text);
        }
        .input {
            width: 100%;
            border: 1.5px solid var(--border);
            border-radius: 14px;
            padding: 13px 15px;
            font-size: 0.96rem;
            font-family: inherit;
            color: var(--text);
            background: #fbfdff;
            outline: none;
            transition: border-color 0.15s ease, box-shadow 0.15s ease;
        }
        .input:focus {
            border-color: var(--primary);
            background: #fff;
            box-shadow: 0 0 0 3px rgba(11, 103, 194, 0.14);
        }
        .hint {
            font-size: 0.77rem;
            color: var(--muted);
            margin: 6px 0 0;
        }
        .results {
            margin-top: 10px;
            display: flex;
            flex-direction: column;
            gap: 8px;
            max-height: 360px;
            overflow-y: auto;
        }
        .result-item {
            width: 100%;
            text-align: left;
            border: 1px solid var(--border);
            background: #f8fbff;
            border-radius: 14px;
            padding: 12px 14px;
            cursor: pointer;
            font-family: inherit;
            transition: border-color 0.12s ease, background 0.12s ease;
        }
        .result-item:hover, .result-item:focus {
            border-color: var(--primary);
            background: var(--primary-soft);
            outline: none;
        }
        .result-name {
            font-size: 0.94rem;
            font-weight: 700;
            color: var(--text);
        }
        .result-meta {
            display: flex;
            flex-wrap: wrap;
            gap: 6px;
            margin-top: 6px;
            align-items: center;
        }
        .badge {
            display: inline-block;
            font-size: 0.73rem;
            font-weight: 700;
            padding: 3px 9px;
            border-radius: 999px;
            background: var(--primary-soft);
            color: var(--primary-dark);
        }
        .badge-blok {
            background: #eef2f6;
            color: #334e68;
            font-weight: 600;
        }
        .selected-box {
            background: var(--primary-soft);
            border: 1.5px solid #a9cef3;
            border-radius: 14px;
            padding: 13px 14px;
            margin-bottom: 14px;
            display: flex;
            justify-content: space-between;
            align-items: flex-start;
            gap: 10px;
        }
        .btn-change {
            border: none;
            background: #fff;
            color: var(--primary-dark);
            border-radius: 10px;
            padding: 6px 10px;
            font-size: 0.75rem;
            font-weight: 700;
            cursor: pointer;
            flex-shrink: 0;
        }
        .btn-primary {
            width: 100%;
            border: none;
            border-radius: 14px;
            padding: 14px;
            font-size: 0.95rem;
            font-weight: 700;
            font-family: inherit;
            background: var(--primary);
            color: #fff;
            cursor: pointer;
            margin-top: 12px;
            transition: background 0.15s ease;
        }
        .btn-primary:hover { background: var(--primary-dark); }
        .btn-primary:disabled { opacity: 0.6; cursor: not-allowed; }
        .btn-secondary {
            width: 100%;
            border: 1.5px solid var(--border);
            border-radius: 14px;
            padding: 12px;
            font-size: 0.9rem;
            font-weight: 700;
            font-family: inherit;
            background: #fff;
            color: var(--text);
            cursor: pointer;
            margin-top: 10px;
        }
        .alert {
            border-radius: 12px;
            padding: 11px 13px;
            font-size: 0.83rem;
            font-weight: 600;
            margin-top: 10px;
        }
        .alert-error { background: var(--danger-soft); color: var(--danger); }
        .success-card {
            text-align: center;
            padding: 28px 20px;
        }
        .check-circle {
            width: 56px;
            height: 56px;
            border-radius: 999px;
            background: var(--success-soft);
            color: var(--success);
            display: inline-flex;
            align-items: center;
            justify-content: center;
            font-size: 1.65rem;
            font-weight: 800;
            margin-bottom: 12px;
        }
        .empty-state {
            text-align: center;
            padding: 16px 8px;
            font-size: 0.83rem;
            color: var(--muted);
        }
        .footer {
            text-align: center;
            font-size: 0.76rem;
            color: var(--muted);
            padding-top: 6px;
        }
        .hidden { display: none !important; }
    </style>
</head>
<body>
    <header class="hero">
        <div class="hero-inner">
            <img src="{{ asset('images/logo-tirta-tama.png') }}" alt="Logo Tirta Tama" class="hero-logo">
            <div>
                <h1>Pendataan Nomor WhatsApp</h1>
                <p>KP-SPAMS Tirta Tama • Desa Tanjung Makmur</p>
            </div>
        </div>
    </header>

    <main class="container">
        <section class="card">
            <div class="progress-row">
                <span>Progres Pengisian</span>
                <strong id="progressText">{{ $filledWa }} / {{ $totalPelanggan }} pelanggan</strong>
            </div>
            <div class="progress-bar">
                <div class="progress-fill" id="progressFill" style="width: {{ $totalPelanggan > 0 ? round(($filledWa / $totalPelanggan) * 100, 1) : 0 }}%"></div>
            </div>
        </section>

        <section class="card" id="formCard">
            <div id="searchStep">
                <label for="searchInput">1. Ketik Nama Anda</label>
                <input
                    id="searchInput"
                    type="search"
                    class="input"
                    placeholder="Contoh: Ahmad, Budi, Siti..."
                    autocomplete="off"
                >
                <p class="hint">Daftar nama yang belum memiliki nomor WA akan muncul otomatis saat Anda mengetik.</p>
                <div id="results" class="results"></div>
            </div>

            <div id="phoneStep" class="hidden">
                <label>1. Pelanggan Terpilih</label>
                <div class="selected-box">
                    <div>
                        <div class="result-name" id="selName">-</div>
                        <div class="result-meta">
                            <span class="badge" id="selJalur">-</span>
                            <span class="badge badge-blok" id="selBlok">-</span>
                        </div>
                    </div>
                    <button type="button" class="btn-change" id="changeBtn">Ganti</button>
                </div>

                <label for="phoneInput">2. Masukkan Nomor WhatsApp Aktif</label>
                <input
                    id="phoneInput"
                    type="tel"
                    inputmode="tel"
                    class="input"
                    placeholder="Contoh: 081234567890"
                    maxlength="20"
                >
                <p class="hint">Digunakan untuk pengiriman informasi tagihan air, bukti bayar, dan QRIS resmi Tirta Tama.</p>

                <div id="formError" class="alert alert-error hidden"></div>

                <button type="button" class="btn-primary" id="submitBtn">Simpan Nomor WhatsApp</button>
            </div>
        </section>

        <section class="card success-card hidden" id="successCard">
            <div class="check-circle">&#10003;</div>
            <h2 style="margin:0 0 6px; font-size:1.15rem; font-weight:800;">Nomor WhatsApp Tersimpan!</h2>
            <p id="successDetail" style="margin:0 0 14px; font-size:0.87rem; color:var(--muted); line-height:1.5;"></p>
            <button type="button" class="btn-primary" id="againBtn">Isi Data Pelanggan Lain</button>
            <a href="{{ url('/cek-tagihan') }}" style="display:block; text-decoration:none;">
                <button type="button" class="btn-secondary">Cek Tagihan Air</button>
            </a>
        </section>

        <p class="footer">Data hanya digunakan oleh pengurus KP-SPAMS Tirta Tama untuk layanan tagihan air.</p>
    </main>

    <script>
        (function () {
            const searchInput = document.getElementById('searchInput');
            const resultsEl = document.getElementById('results');
            const searchStep = document.getElementById('searchStep');
            const phoneStep = document.getElementById('phoneStep');
            const formCard = document.getElementById('formCard');
            const successCard = document.getElementById('successCard');
            const selName = document.getElementById('selName');
            const selJalur = document.getElementById('selJalur');
            const selBlok = document.getElementById('selBlok');
            const changeBtn = document.getElementById('changeBtn');
            const phoneInput = document.getElementById('phoneInput');
            const submitBtn = document.getElementById('submitBtn');
            const formError = document.getElementById('formError');
            const successDetail = document.getElementById('successDetail');
            const againBtn = document.getElementById('againBtn');
            const progressText = document.getElementById('progressText');
            const progressFill = document.getElementById('progressFill');

            let selectedCustomer = null;
            let searchTimer = null;
            let activeRequest = 0;

            function escapeHtml(s) {
                const div = document.createElement('div');
                div.textContent = s == null ? '' : String(s);
                return div.innerHTML;
            }

            function showError(msg) {
                formError.textContent = msg;
                formError.classList.remove('hidden');
            }

            function clearError() {
                formError.textContent = '';
                formError.classList.add('hidden');
            }

            function updateProgress(filled, total) {
                progressText.textContent = filled + ' / ' + total + ' pelanggan';
                const pct = total > 0 ? Math.min(100, Math.round((filled / total) * 1000) / 10) : 0;
                progressFill.style.width = pct + '%';
            }

            function renderResults(items, q) {
                if (!q) {
                    resultsEl.innerHTML = '';
                    return;
                }
                if (!items || items.length === 0) {
                    resultsEl.innerHTML = '<div class="empty-state">Tidak ditemukan nama yang belum memiliki nomor WA untuk "<strong>' + escapeHtml(q) + '</strong>".</div>';
                    return;
                }
                resultsEl.innerHTML = items.map(function (item) {
                    return '<button type="button" class="result-item" data-id="' + item.id + '">' +
                        '<div class="result-name">' + escapeHtml(item.nama_lengkap) + '</div>' +
                        '<div class="result-meta">' +
                            '<span class="badge">Jalur ' + escapeHtml(item.jalur) + '</span>' +
                            '<span class="badge badge-blok">' + escapeHtml(item.blok) + '</span>' +
                        '</div>' +
                    '</button>';
                }).join('');

                resultsEl.querySelectorAll('.result-item').forEach(function (btn, idx) {
                    btn.addEventListener('click', function () {
                        selectCustomer(items[idx]);
                    });
                });
            }

            function selectCustomer(item) {
                selectedCustomer = item;
                selName.textContent = item.nama_lengkap;
                selJalur.textContent = 'Jalur ' + item.jalur;
                selBlok.textContent = item.blok;
                phoneInput.value = '';
                clearError();
                searchStep.classList.add('hidden');
                phoneStep.classList.remove('hidden');
                setTimeout(function () { phoneInput.focus(); }, 60);
            }

            function resetToSearch() {
                selectedCustomer = null;
                phoneInput.value = '';
                searchInput.value = '';
                resultsEl.innerHTML = '';
                clearError();
                phoneStep.classList.add('hidden');
                searchStep.classList.remove('hidden');
                successCard.classList.add('hidden');
                formCard.classList.remove('hidden');
                setTimeout(function () { searchInput.focus(); }, 60);
            }

            searchInput.addEventListener('input', function () {
                const q = searchInput.value.trim();
                clearTimeout(searchTimer);
                if (q.length === 0) {
                    resultsEl.innerHTML = '';
                    return;
                }
                const reqId = ++activeRequest;
                searchTimer = setTimeout(async function () {
                    try {
                        const res = await fetch('/api/v1/public/wa-survey/search?q=' + encodeURIComponent(q), {
                            headers: { 'Accept': 'application/json' }
                        });
                        const json = await res.json();
                        if (reqId !== activeRequest) return;
                        renderResults(json.data || [], q);
                    } catch (_) {
                        if (reqId !== activeRequest) return;
                        resultsEl.innerHTML = '<div class="empty-state">Gagal memuat daftar nama. Periksa koneksi internet Anda.</div>';
                    }
                }, 140);
            });

            changeBtn.addEventListener('click', function () {
                phoneStep.classList.add('hidden');
                searchStep.classList.remove('hidden');
                clearError();
                searchInput.focus();
            });

            againBtn.addEventListener('click', resetToSearch);

            submitBtn.addEventListener('click', async function () {
                if (!selectedCustomer) return;
                const phone = phoneInput.value.trim();
                if (!phone) {
                    showError('Masukkan nomor WhatsApp yang aktif terlebih dahulu.');
                    phoneInput.focus();
                    return;
                }

                clearError();
                submitBtn.disabled = true;
                submitBtn.textContent = 'Menyimpan...';

                try {
                    const res = await fetch('/api/v1/public/wa-survey/submit', {
                        method: 'POST',
                        headers: {
                            'Content-Type': 'application/json',
                            'Accept': 'application/json'
                        },
                        body: JSON.stringify({
                            pelanggan_id: selectedCustomer.id,
                            nomor_telepon: phone
                        })
                    });
                    const json = await res.json();
                    if (!res.ok || !json.success) {
                        showError(json.message || 'Gagal menyimpan nomor WhatsApp.');
                        submitBtn.disabled = false;
                        submitBtn.textContent = 'Simpan Nomor WhatsApp';
                        return;
                    }

                    const d = json.data;
                    updateProgress(d.filled_wa, d.total_pelanggan);
                    successDetail.innerHTML =
                        '<strong>' + escapeHtml(d.nama_lengkap) + '</strong><br>' +
                        'Jalur ' + escapeHtml(d.jalur) + ' &bull; ' + escapeHtml(d.blok) + '<br>' +
                        'WhatsApp: <strong>' + escapeHtml(d.nomor_telepon) + '</strong>';
                    formCard.classList.add('hidden');
                    successCard.classList.remove('hidden');
                } catch (_) {
                    showError('Terjadi gangguan koneksi. Silakan coba beberapa saat lagi.');
                } finally {
                    submitBtn.disabled = false;
                    submitBtn.textContent = 'Simpan Nomor WhatsApp';
                }
            });
        })();
    </script>
</body>
</html>
