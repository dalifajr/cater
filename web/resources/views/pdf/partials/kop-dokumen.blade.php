@php
    $org = \App\Models\AppSetting::organizationProfilePayload();
    $logoDataUri = \App\Models\AppSetting::resolveOrgLogoDataUri();
@endphp

<div style="margin-bottom: 14px;">
    <table style="width: 100%; border-collapse: collapse; margin: 0; border: none; background: transparent;">
        <tr>
            @if($logoDataUri)
                <td style="width: 102px; text-align: center; vertical-align: middle; padding: 0 8px 6px 8px; border: none; border-bottom: none; background: transparent;">
                    <img src="{{ $logoDataUri }}" alt="Logo {{ $org['org_name'] }}" style="width: 76px; height: 76px; object-fit: contain; display: block; margin: 0 auto;">
                </td>
            @endif
            <td style="text-align: center; vertical-align: middle; padding: 0 12px 6px 4px; border: none; border-bottom: none; background: transparent; color: #000000;">
                <div style="font-size: 10.5px; font-weight: bold; letter-spacing: 0.2px; line-height: 1.25; text-transform: uppercase; color: #000000;">
                    KELOMPOK PENGELOLA SARANA PRASARANA AIR MINUM DAN SANITASI
                </div>
                <div style="font-size: 18.5px; font-weight: bold; letter-spacing: 0.5px; line-height: 1.18; margin: 2px 0; text-transform: uppercase; color: #000000;">
                    {{ $org['org_name'] }}
                </div>
                @if(!empty($org['kop_line_desa_kec']))
                    <div style="font-size: 10.8px; font-weight: bold; letter-spacing: 0.2px; line-height: 1.25; text-transform: uppercase; color: #000000;">
                        {{ $org['kop_line_desa_kec'] }}
                    </div>
                @endif
                @if(!empty($org['kop_line_kab_prov']))
                    <div style="font-size: 10.5px; font-weight: bold; letter-spacing: 0.2px; line-height: 1.25; text-transform: uppercase; color: #000000;">
                        {{ $org['kop_line_kab_prov'] }}
                    </div>
                @endif
                @if(!empty($org['kop_line_alamat']))
                    <div style="font-size: 8.6px; font-weight: normal; line-height: 1.3; margin-top: 3px; color: #111827;">
                        {{ $org['kop_line_alamat'] }}
                    </div>
                @endif
            </td>
        </tr>
    </table>
    <div style="border-top: 1px solid #000000; height: 2px; border-bottom: 2.5px solid #000000; margin-top: 4px;"></div>

    @if(!empty($docTitle) || !empty($docSubtitle))
        <div style="text-align: center; margin-top: 10px;">
            @if(!empty($docTitle))
                <div style="font-size: 12px; font-weight: bold; text-transform: uppercase; letter-spacing: 0.3px; color: #0f172a;">
                    {{ $docTitle }}
                </div>
            @endif
            @if(!empty($docSubtitle))
                <div style="font-size: 9.5px; color: #475569; margin-top: 2px;">
                    {{ $docSubtitle }}
                </div>
            @endif
        </div>
    @endif
</div>
