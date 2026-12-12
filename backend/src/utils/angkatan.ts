/**
 * Menurunkan angkatan dari NIM.
 *
 * Aturan ini sama dengan filter angkatan pada halaman Data Mahasiswa dan
 * statistik pemetaan: tahun penuh di awal NIM (mis. 2024) dipakai lebih dulu,
 * lalu dua digit awal ditafsirkan sebagai tahun 20xx.
 *
 * Angkatan tidak disimpan di database karena SIMAT tidak menyediakan field
 * angkatan eksplisit pada referensi yang tersedia.
 */
export function getAngkatan(nim: string | null | undefined): string | null {
    const value = (nim ?? "").trim();

    if (!value) return null;

    const fullYear = value.match(/^(20\d{2})/);
    if (fullYear?.[1]) return fullYear[1];

    const shortYear = value.match(/^(\d{2})/);
    if (shortYear?.[1]) return `20${shortYear[1]}`;

    return null;
}
