namespace VeliAkademisi;

// Bir hikâyenin listede görünen bilgileri.
public record HikayeTanimi(string Kod, string Modul, string Ad);

// Sitedeki hikâyeler ve açılma sırası. Sıra ve adlar tanım belgesindeki tablodan alınmıştır.
public static class Hikayeler
{
    public static readonly IReadOnlyList<HikayeTanimi> Tanimlar = new[]
    {
        new HikayeTanimi("el1", "1. hikâye", "Yemek Sıcaktı"),
        new HikayeTanimi("el2", "2. hikâye", "Pazara Yeniden Gittik"),
        new HikayeTanimi("el3", "3. hikâye", "Kapımız Yeniden Açıldı"),
        new HikayeTanimi("el4", "4. hikâye", "Oturarak İçilen Çay"),
        new HikayeTanimi("el5", "5. hikâye", "Uykusuz Ev"),
        new HikayeTanimi("el6", "6. hikâye", "Bu Kez Kurabiyeler Benden"),
        new HikayeTanimi("el7", "7. hikâye", "Ben Yorulmam Sanıyordum"),
    };

    public static readonly IReadOnlyList<string> Sira = Tanimlar.Select(t => t.Kod).ToList();

    // Hikâyenin sıradaki yeri (el1 = 0). Listede yoksa -1.
    public static int SiraNo(string hikaye)
    {
        for (int k = 0; k < Sira.Count; k++) if (Sira[k] == hikaye) return k;
        return -1;
    }

    // Adresteki hikâye kodu bu listede yoksa geçersizdir.
    public static bool GecerliMi(string hikaye) => Sira.Contains(hikaye);

    // Geçici olarak kapatılan hikâyeler (ayar: "Uygulama:KapaliHikayeler", ör. "el4" ya da "el3,el4").
    // Kapalı hikâye hiçbir veliye açılmaz, sırada atlanır; velilerin kayıtları silinmez.
    static IReadOnlySet<string> _kapali = new HashSet<string>();

    public static bool KapaliMi(string hikaye) => _kapali.Contains(hikaye);

    // Site açılırken bir kez çağrılır. Yanlış yazılmış bir ayar sessizce geçilmez: site açılmaz ve nedenini yazar.
    public static void KapalilariAyarla(string? ayar)
    {
        var kodlar = (ayar ?? "").Split(',', StringSplitOptions.RemoveEmptyEntries | StringSplitOptions.TrimEntries).ToHashSet();
        var bilinmeyen = kodlar.Where(k => !GecerliMi(k)).ToList();
        if (bilinmeyen.Count > 0)
            throw new InvalidDataException($"Uygulama:KapaliHikayeler: bilinmeyen hikâye kodu \"{string.Join(", ", bilinmeyen)}\"");
        if (kodlar.Count == Sira.Count)
            throw new InvalidDataException("Uygulama:KapaliHikayeler: bütün hikâyeler kapatılamaz");
        _kapali = kodlar;
    }

    // Sıradaki bir önceki / bir sonraki hikâye; kapalı olanlar atlanır. Yoksa null.
    public static string? Onceki(string hikaye) => Sira.Take(SiraNo(hikaye)).LastOrDefault(h => !KapaliMi(h));
    public static string? Sonraki(string hikaye) => Sira.Skip(SiraNo(hikaye) + 1).FirstOrDefault(h => !KapaliMi(h));
}
