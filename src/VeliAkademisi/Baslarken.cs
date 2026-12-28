namespace VeliAkademisi;

// "Başlarken" ekranı (17 Aralık 2026): hikâyelerden önce amacı ve kime danışılacağını anlatır.
//   /v/{kod}/baslarken/                   → ekran
//   /v/{kod}/baslarken/ses/baslarken.mp3  → okunuşu (sunucudaki ses klasörünün kökündeki baslarken.mp3)
// Veli bağlantısını ilk açtığında çıkar. "Hikâyelere başla" denince telefona yalnızca "görüldü" bilgisini tutan bir
// çerez yazılır ve bir daha kendiliğinden çıkmaz (yeni telefonda ya da tarayıcıda bir kez daha çıkar).
// Sonradan Hikâyeler listesinin en üstündeki "Başlarken" satırından açılır. Ses dosyası yoksa yalnızca yazı görünür.
public static class Baslarken
{
    public const string Cerez = "el-baslarken";   // yeni ad: eski sitenin çerezi olan telefonlarda da yeni ekran bir kez çıksın
    public const string SesDosyasi = "baslarken.mp3";

    // Her satır bir paragraf; ses kaydı da bu metindir. Biri değişirse öteki de değişmelidir.
    static readonly string[] Metin =
    {
        "Hoş geldiniz. Bu hikâyeler sizin için hazırlandı.",
        "Amacımız yükünüzü hafifletmek ve iyi oluşunuzu desteklemek.",
        "Hikâyelerde sizinkine benzer günler yaşayan aileler göreceksiniz. Hiçbiri bu yolu tek başına yürümüyor. Siz de yalnız değilsiniz, okulda size destek olacak kişiler var.",
        "Yorulduğunuzda, kaygılandığınızda ya da kendinizi yalnız hissettiğinizde rehberlik servisiyle görüşün. Hikâyelerle ilgili aklınıza takılanları da rehberlik servisine sorabilirsiniz.",
        "Çocuğunuza evde bir şey öğretmek istediğinizde, bağırma, vurma gibi davranışlarda ya da mahremiyet konusunda mutlaka özel eğitim öğretmeniyle konuşun.",
        "Çocuğunuzun bir ağrısı olduğunu düşünüyorsanız, uykusu bozulduysa ya da birden değiştiyse okul hemşiresine veya doktora danışın.",
        "Kime soracağınızı bilemediğinizde hangimize ulaşabilirseniz ulaşın. Biz kendi aramızda görüşür, size birlikte yardımcı oluruz.",
        "Hikâyelerin arasında size küçük sorular soracağız. Yanlış anlamanızı istemeyiz, bu bir sınav değil, not da verilmiyor. Doğru cevabı bulmaya çalışmayın, içinizden geleni seçin. Sorular yalnızca biraz durup birlikte düşünmek için.",
    };

    public static bool GorulduMu(HttpRequest istek) => istek.Cookies.ContainsKey(Cerez);

    public static void GorulduYaz(HttpContext http) => http.Response.Cookies.Append(Cerez, "1", new CookieOptions
    {
        Path = "/v/", HttpOnly = true, Secure = http.Request.IsHttps, SameSite = SameSiteMode.Lax,
        MaxAge = TimeSpan.FromDays(365), IsEssential = true,
    });

    const string Betik = """
        <script>
        (function () {
          var d = document.getElementById('dinle'), s = new Audio('ses/baslarken.mp3');
          s.preload = 'auto';
          d.onclick = function () { if (s.paused) s.play().catch(function () {}); else s.pause(); };
          s.onplay = function () { d.textContent = '❚❚ Duraklat'; };
          s.onpause = function () { d.textContent = s.ended ? '▶ Yeniden dinle' : '▶ Devam et'; };
          s.onended = function () { d.textContent = '▶ Yeniden dinle'; };
          s.onerror = function () { d.hidden = true; d.style.display = 'none'; };
          document.addEventListener('visibilitychange', function () { if (document.hidden) s.pause(); });
        })();
        </script>
        """;

    public static string Sayfa(string ekBaslik, string yaziTipi, string kod, bool sesVar, bool goruldu) => $$$"""
        <!doctype html>
        <html lang="tr">
        <head>
        <meta charset="utf-8">
        <title>El Ele · Başlarken</title>
        {{{ekBaslik}}}{{{yaziTipi}}}
        <style>
        :root{--bg:#EEF2F1;--surface:#FFFFFF;--ink:#1E2B2E;--muted:#5B6B6E;--accent:#1E6B66;--accent-ink:#FFFFFF;--line:#D5DEDC}
        @media (prefers-color-scheme: dark){:root{--bg:#121A1B;--surface:#1B2628;--ink:#E8EFEE;--muted:#A3B3B2;--accent:#5FB7AE;--accent-ink:#0E1A1A;--line:#2C3A3C;color-scheme:dark}}
        *{box-sizing:border-box}
        body{margin:0;background:var(--bg);color:var(--ink);font-family:"Nunito","Segoe UI",system-ui,sans-serif;font-size:20px;line-height:1.5}
        main{max-width:560px;margin:0 auto;padding:16px max(16px,env(safe-area-inset-right,0px)) 0 max(16px,env(safe-area-inset-left,0px));display:flex;flex-direction:column;gap:14px}
        .marka{font-family:"Baloo 2","Trebuchet MS",sans-serif;font-weight:700;font-size:15px;letter-spacing:.06em;text-transform:uppercase;color:var(--accent)}
        h1{font-family:"Baloo 2","Trebuchet MS",sans-serif;font-size:32px;line-height:1.15;margin:0}
        .kutu{background:var(--surface);border:1px solid var(--line);border-radius:18px;padding:18px;display:flex;flex-direction:column;gap:14px}
        .kutu p{margin:0;font-weight:700}
        .not{margin:0;font-size:14px;color:var(--muted);text-align:center}
        .dugme{display:flex;align-items:center;justify-content:center;width:100%;min-height:60px;border-radius:16px;border:0;font:inherit;font-weight:800;text-align:center;text-decoration:none;cursor:pointer;background:var(--accent);color:var(--accent-ink)}
        #dinle{background:var(--surface);color:var(--accent);border:3px solid var(--accent)}
        .dugme:focus-visible{outline:3px solid var(--accent);outline-offset:3px}
        .alt{position:sticky;bottom:0;background:var(--bg);padding:10px 0 calc(12px + env(safe-area-inset-bottom,0px))}
        </style>
        </head>
        <body>
        <main>
          <span class="marka">El Ele</span>
          <h1>Başlarken</h1>
          {{{(sesVar ? "<button class=\"dugme\" id=\"dinle\" type=\"button\">▶ Dinle</button>" : "")}}}
          <div class="kutu" id="metin">
        {{{string.Join("\n", Metin.Select(p => $"    <p>{p}</p>"))}}}
          </div>
          {{{(sesVar ? "<p class=\"not\">Seslendirme yapay zekâ ile hazırlanmıştır (elevenlabs.io).</p>" : "")}}}
          <div class="alt"><a class="dugme" id="basla" href="/v/{{{kod}}}/baslarken/tamam">{{{(goruldu ? "Hikâyelere dön" : "Hikâyelere başla")}}}</a></div>
        </main>
        {{{(sesVar ? Betik : "")}}}
        </body>
        </html>
        """;
}
