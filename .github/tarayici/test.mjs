// Tarayıcı testi: el1 hikâye sayfasını gerçek bir Chrome'da açar ve kayıt kancasını (kanca.js) sınar.
// Kullanım: node test.mjs <site adresi> <veli kodu> <ilk sorunun adım numarası>
// Bir kontrol tutmazsa hata koduyla biter.
import puppeteer from 'puppeteer';

const [ADRES, KOD, SORU, KOD_HEPSI, KOD_MATERYAL] = process.argv.slice(2);   // KOD_HEPSI: bütün hikâyeleri bitirmiş veli
const SORU_ADIMI = Number(SORU);
let hata = 0;
function kontrol(aciklama, beklenen, gelen) {
  if (String(beklenen) === String(gelen)) console.log(`  TAMAM  ${aciklama}`);
  else {
    console.log(`  HATA   ${aciklama} — beklenen: [${beklenen}], gelen: [${gelen}]`);
    console.log(`::error::Tarayıcı: ${aciklama} — beklenen: [${beklenen}], gelen: [${gelen}]`);
    hata = 1;
  }
}

const tarayici = await puppeteer.launch({ args: ['--no-sandbox', '--autoplay-policy=no-user-gesture-required'] });
try {
  const sayfa = await tarayici.newPage();

  // Sayfada yakalanmamış bir JavaScript hatası olursa not edilir (kanca sayfayı bozmamalı).
  const sayfaHatalari = [];
  sayfa.on('pageerror', h => sayfaHatalari.push(String(h)));

  // Sitenin dışındaki bir sunucuya giden her istek not edilir (olmamalı: yazı tipleri dahil her şey siteden gelir).
  const disIstekler = [];
  sayfa.on('request', r => { const u = new URL(r.url()); if (u.origin !== new URL(ADRES).origin && u.protocol.startsWith('http')) disIstekler.push(u.host); });

  // Tarayıcının gönderdiği kayıt isteklerini ve sunucunun cevaplarını dinle.
  const kayitlar = [];
  sayfa.on('response', async c => {
    const u = new URL(c.url());
    if (u.pathname.startsWith('/api/') && c.request().method() === 'POST') {   // yalnızca kayıtlar
      kayitlar.push({ yol: u.pathname, durum: c.status(), veri: JSON.parse(c.request().postData() || '{}') });
    }
  });
  const kayitBekle = (yol, kosul) => sayfa.waitForResponse(
    c => new URL(c.url()).pathname === yol && kosul(JSON.parse(c.request().postData() || '{}')), { timeout: 15000 });

  const durumBekle = () => sayfa.waitForResponse(c => new URL(c.url()).pathname === '/api/durum', { timeout: 15000 });

  console.log('a) Sayfa açılıyor (yeni veli)');
  let durumCevabi = durumBekle();
  await sayfa.goto(`${ADRES}/v/${KOD}/el1/`, { waitUntil: 'load' });
  kontrol('açılışta durum soruldu ve cevap geldi', 200, (await durumCevabi).status());
  kontrol('başlat düğmesi görünüyor', true, !!(await sayfa.$('#basla')));
  kontrol('yarım ilerleme yok: düğme yazısı değişmedi', 'Hikâyeyi başlat', await sayfa.$eval('#basla', b => b.textContent.trim()));
  kontrol('açılışta henüz kayıt gönderilmedi', 0, kayitlar.length);
  kontrol('yapay zekâ notu, başlat düğmesinin hemen altında', 'Seslendirme ve görseller yapay zekâ ile hazırlanmıştır.',
    await sayfa.$eval('#basla', b => b.nextElementSibling && b.nextElementSibling.textContent));
  // Yazı tipleri sitenin kendi sunucusundan yüklendi mi ve Türkçe harfleri (ğ ş İ ı ç ö ü) kapsıyor mu?
  const yazitipi = await sayfa.evaluate(async () => {
    await Promise.all([document.fonts.load('700 32px "Baloo 2"', 'ğşİıçöü'), document.fonts.load('800 18px "Nunito"', 'ğşİıçöü'),
                       document.fonts.load('500 18px "Nunito"', 'ğşİıçöü')]);
    return [...document.fonts].filter(f => f.status === 'loaded').map(f => f.family.replace(/"/g, '') + ' ' + f.weight).sort().join(',');
  });
  kontrol('yazı tipleri yüklendi (Baloo 2 ve Nunito, Türkçe harflerle)', true,
    ['Baloo 2 700', 'Nunito 500', 'Nunito 800'].every(x => yazitipi.includes(x)));

  console.log('b) "Hikâyeyi başlat" düğmesine basılıyor');
  const ilkKayit = kayitBekle('/api/ilerleme', v => v.adim === 0);
  await sayfa.click('#basla');
  const c1 = await ilkKayit;
  kontrol('adım 0 için ilerleme kaydı gönderildi ve kabul edildi', 204, c1.status());

  console.log(`c) İlk soruya (adım ${SORU_ADIMI}) geçiliyor`);
  // Sayfanın kendi değişkeni ve işlevi kullanılır: i (adım) ve render(). Ses beklenmesin diye doğrudan atlanır.
  const soruKaydi = kayitBekle('/api/ilerleme', v => v.adim === SORU_ADIMI);
  await sayfa.evaluate(`i = ${SORU_ADIMI}; render();`);
  kontrol(`adım ${SORU_ADIMI} için ilerleme kaydı kabul edildi`, 204, (await soruKaydi).status());
  kontrol('soru ekranında 3 şık var', 3, (await sayfa.$$('.opt')).length);

  console.log('d) B şıkkına dokunuluyor');
  const cevapKaydi = kayitBekle('/api/cevap', v => v.adim === SORU_ADIMI);
  await sayfa.click('.opt[data-i="1"]');
  const c3 = await cevapKaydi;
  kontrol('cevap kaydı kabul edildi', 204, c3.status());
  kontrol('gönderilen seçim B (1)', 1, JSON.parse(c3.request().postData()).secim);
  // Sayfanın kendi davranışı da sürmeli: seçilen şık işaretlenir, geri bildirim görünür.
  kontrol('sayfa B şıkkını işaretledi', true, await sayfa.$eval('.opt[data-i="1"]', b => b.classList.contains('on')));
  kontrol('sayfa geri bildirimi gösterdi', true, !!(await sayfa.$('.fb')));

  console.log('e) Fikir değiştirilip C şıkkına dokunuluyor');
  const cevapKaydi2 = kayitBekle('/api/cevap', v => v.adim === SORU_ADIMI && v.secim === 2);
  await sayfa.click('.opt[data-i="2"]');
  kontrol('ikinci cevap kaydı kabul edildi', 204, (await cevapKaydi2).status());

  console.log('f) Sayfa kapatılıp yeniden açılıyor (kaldığı yerden devam)');
  durumCevabi = durumBekle();
  await sayfa.goto(`${ADRES}/v/${KOD}/el1/`, { waitUntil: 'load' });
  await durumCevabi;
  await sayfa.waitForFunction(() => document.getElementById('basla').textContent.trim() !== 'Hikâyeyi başlat', { timeout: 5000 })
    .catch(() => {});
  kontrol('düğme yazısı', 'Kaldığınız yerden devam edin', await sayfa.$eval('#basla', b => b.textContent.trim()));
  const devamKaydi = kayitBekle('/api/ilerleme', v => true);
  await sayfa.click('#basla');
  const dk = await devamKaydi;
  kontrol(`dokununca doğrudan kaldığı adım (${SORU_ADIMI}) açıldı`, SORU_ADIMI, JSON.parse(dk.request().postData()).adim);
  kontrol('açılan ekran soru ekranı (3 şık)', 3, (await sayfa.$$('.opt')).length);

  console.log('g) Hikâyeler listesi');
  kontrol('Hikâyeler düğmesi üst çubukta', true, !!(await sayfa.$('.top #moduller')));
  await sayfa.click('#moduller');
  await sayfa.waitForSelector('.va-satir', { timeout: 10000 });
  const satirlar = await sayfa.$$eval('.va-satir', s => s.map(x => x.dataset.hikaye + ':' + x.querySelector('.va-durum').textContent
    + (x.getAttribute('aria-disabled') === 'true' ? ':kapalı' : '')));
  kontrol('listede 7 hikâye var', 7, satirlar.length);
  kontrol('el1 "Devam ediyor", tıklanabilir', 'el1:Devam ediyor', satirlar[0]);
  kontrol('el2 "Kilitli", tıklanamaz', 'el2:Kilitli:kapalı', satirlar[1]);
  kontrol('bulunulan hikâye işaretli', 'el1', await sayfa.$eval('.va-satir.su-an', x => x.dataset.hikaye));
  kontrol('liste açılınca hikâye duraklatıldı', 'Devam et', await sayfa.$eval('#dur', b => b.textContent.trim()));
  await sayfa.click('.va-satir[data-hikaye="el2"]');
  await new Promise(r => setTimeout(r, 500));
  kontrol('kilitli hikâyeye dokununca sayfa değişmedi', `/v/${KOD}/el1/`, new URL(sayfa.url()).pathname);
  await sayfa.click('#va-kapat');
  kontrol('Kapat ile liste kapandı', false, !!(await sayfa.$('.va-perde')));
  await sayfa.click('#moduller');
  await sayfa.waitForSelector('.va-satir', { timeout: 10000 });
  await Promise.all([sayfa.waitForNavigation({ waitUntil: 'load' }), sayfa.click('.va-satir[data-hikaye="el1"]')]);
  kontrol('açık hikâyeye dokununca o hikâye açıldı', `/v/${KOD}/el1/`, new URL(sayfa.url()).pathname);

  console.log('h) Telefon ekranı (iPhone 13 taklidi)');
  {
    const telefon = await tarayici.newPage();
    // iPhone 13 ekranı: 390×844, mobil tarayıcı (isMobile: sayfadaki ekran satırını dikkate alır)
    await telefon.setViewport({ width: 390, height: 844, deviceScaleFactor: 3, isMobile: true, hasTouch: true });
    await telefon.goto(`${ADRES}/v/${KOD}/el1/`, { waitUntil: 'load' });
    const olcu = await telefon.evaluate(() => ({ genislik: window.innerWidth,
      yatayKayma: document.documentElement.scrollWidth > window.innerWidth }));
    kontrol('sayfa ekran genişliğinde (390 px) çiziliyor', 390, olcu.genislik);
    kontrol('sayfa yana kaymıyor', false, olcu.yatayKayma);
    await telefon.goto(`${ADRES}/v/${KOD_HEPSI}/el1/`, { waitUntil: 'load' });   // ilk velinin kayıtları değişmesin
    await telefon.setViewport({ width: 360, height: 740, deviceScaleFactor: 2, isMobile: true, hasTouch: true });
    await telefon.evaluate('i = 1; render();');
    await new Promise(r => setTimeout(r, 300));
    kontrol('360 px telefonda hikâye sürerken dört düğme tek satırda, yana kayma yok', '4|1|false', await telefon.evaluate(() => {
      const d = [...document.querySelectorAll('.top .icon')].filter(b => !b.hidden);
      return d.length + '|' + new Set(d.map(b => Math.round(b.getBoundingClientRect().top))).size + '|' + (document.documentElement.scrollWidth > window.innerWidth);
    }));
    if (process.env.EKRAN) await telefon.screenshot({ path: `${process.env.EKRAN}/ust360.png` });
    await telefon.close();
  }

  console.log('i) Hikâye sonu: materyaller ve "Sonraki hikâye"');
  {
    const durumGeldi = durumBekle();
    await sayfa.goto(`${ADRES}/v/${KOD_MATERYAL}/el1/`, { waitUntil: 'load' });
    await durumGeldi;
    await sayfa.click('#basla');
    await sayfa.evaluate('i = STEPS.length - 1; render();');   // kapanış ekranına geç
    await sayfa.waitForSelector('.va-son', { timeout: 10000 });
    kontrol('kapanış yazısı ekranda', true, !!(await sayfa.$('.close')));
    const kucukler = await sayfa.$$eval('.va-materyaller .va-kucuk img', l => l.map(x => x.getAttribute('src')));
    kontrol('materyaller kartında 1 görsel', 'materyal/kart-deneme.webp', kucukler.join(','));
    await sayfa.waitForFunction(() => { const r = document.querySelector('.va-kucuk img'); return r && r.complete && r.naturalWidth > 0; },
      { timeout: 10000 }).then(() => kontrol('görsel yüklendi', true, true), () => kontrol('görsel yüklendi', true, false));
    await sayfa.click('.va-kucuk');
    kontrol('dokununca büyük görünüm açıldı', true, !!(await sayfa.$('.va-buyuk')));
    kontrol('İndir düğmesi: dosya ve indirme özelliği', 'materyal/kart-deneme.webp|kart-deneme.webp',
      await sayfa.$eval('#va-indir', a => a.getAttribute('href') + '|' + a.getAttribute('download')));
    await sayfa.click('#va-buyuk-kapat');
    kontrol('Kapat ile büyük görünüm kapandı', false, !!(await sayfa.$('.va-buyuk')));
    kontrol('Tohum bağlantısı: yeni sekmede, adres bilgisi taşımadan', 'https://www.tohumotizm.org.tr/|_blank|noopener noreferrer',
      await sayfa.$eval('.va-dis', a => [a.getAttribute('href'), a.target, a.rel].join('|')));
    // Teşhis: düğmenin üstü başka bir şeyle (ör. alttaki yapışık "Baştan izle" çubuğu) kapalı mı?
    const ustuKapali = async () => sayfa.$eval('#va-sonraki', b => {
      const r = b.getBoundingClientRect(); const ust = document.elementFromPoint(r.left + r.width / 2, r.top + r.height / 2);
      return ust === b || b.contains(ust) ? 'açık' : 'kapalı: ' + (ust ? (ust.id || ust.className || ust.tagName) : 'ekran dışında');
    });
    kontrol('"Sonraki hikâye" alt çubukta, "Baştan izle"nin solunda', 'va-sonraki,ileri',
      await sayfa.$$eval('#nav > button', l => l.map(x => x.id).join(',')));
    for (const konum of ['start', 'end']) {   // sayfa başta da sonda da: düğmenin üstü hiçbir şeyle kapalı olmamalı
      await sayfa.evaluate(k => window.scrollTo(0, k === 'start' ? 0 : document.documentElement.scrollHeight), konum);
      kontrol(`sayfa ${konum === 'start' ? 'başındayken' : 'sonundayken'} düğmenin üstü açık`, 'açık', await ustuKapali());
    }
    await Promise.all([sayfa.waitForNavigation({ waitUntil: 'load', timeout: 15000 }), sayfa.click('#va-sonraki')]);
    kontrol('"Sonraki hikâye" → el2 açıldı', `/v/${KOD_MATERYAL}/el2/`, new URL(sayfa.url()).pathname);

    // Son hikâyede (el7) "Sonraki hikâye" yok; gerçek materyaller: 2 kart görseli ve yazdırılabilir PDF düğmesi.
    const durum7 = durumBekle();
    await sayfa.goto(`${ADRES}/v/${KOD_HEPSI}/el7/`, { waitUntil: 'load' });
    await durum7;
    await sayfa.evaluate('i = STEPS.length - 1; render();');
    await new Promise(r => setTimeout(r, 1000));
    kontrol('el7 kapanışı: "Sonraki hikâye" yok, materyal kartı var', 'false|true',
      `${!!(await sayfa.$('#va-sonraki'))}|${!!(await sayfa.$('.va-materyaller'))}`);
    kontrol('el7 materyalleri: 2 kart görseli, başlıklarıyla', 'Evdeki işler: görünenler ve görünmeyenler|Benim saatim',
      (await sayfa.$$eval('.va-materyaller .va-kucuk span', l => l.map(x => x.textContent))).join('|'));
    kontrol('el7 PDF düğmesi: dosya ve indirme özelliği', 'materyal/el7-kartlar.pdf|el7-kartlar.pdf|Kartları yazdırmak için PDF olarak indir',
      await sayfa.$eval('#va-pdf', a => [a.getAttribute('href'), a.getAttribute('download'), a.textContent].join('|')));
    await sayfa.waitForFunction(() => [...document.querySelectorAll('.va-kucuk img')].every(r => r.complete && r.naturalWidth > 0),
      { timeout: 10000 }).then(() => kontrol('el7 kart görselleri yüklendi', true, true), () => kontrol('el7 kart görselleri yüklendi', true, false));
    kontrol('el7 kapanışı: "Baştan izle" düğmesi yerinde', 'Baştan izle', await sayfa.$eval('#ileri', b => b.textContent.trim()));
    await sayfa.click('#ileri');   // Baştan izle
    kontrol('"Baştan izle"den sonra alt çubukta yalnızca kendi düğmesi kalır', 'ileri',
      await sayfa.$$eval('#nav > button', l => l.map(x => x.id).join(',')));
  }

  console.log('i1) Başlarken ekranı');
  {
    const baglam = await tarayici.createBrowserContext();   // ilk kez açan telefon
    const t = await baglam.newPage();
    t.on('pageerror', h => sayfaHatalari.push('baslarken: ' + h));
    await t.setViewport({ width: 390, height: 844, isMobile: true, hasTouch: true });
    await t.goto(`${ADRES}/v/${KOD_HEPSI}`, { waitUntil: 'load' });
    kontrol('ilk açılışta Başlarken ekranı', `/v/${KOD_HEPSI}/baslarken/`, new URL(t.url()).pathname);
    kontrol('8 paragraf, yana kayma yok', '8|false', await t.evaluate(() => document.querySelectorAll('#metin p').length + '|'
      + (document.documentElement.scrollWidth > window.innerWidth)));
    await t.click('#dinle');
    await t.waitForFunction(() => document.getElementById('dinle').textContent.includes('Duraklat'), { timeout: 8000 })
      .then(() => kontrol('Dinle: ses çalıyor', true, true), () => kontrol('Dinle: ses çalıyor', true, false));
    if (process.env.EKRAN) await t.screenshot({ path: `${process.env.EKRAN}/baslarken.png`, fullPage: true });
    await t.click('#dinle');
    await t.waitForFunction(() => document.getElementById('dinle').textContent.includes('Devam et'), { timeout: 8000 })
      .then(() => kontrol('yeniden dokununca duraklıyor', true, true), () => kontrol('yeniden dokununca duraklıyor', true, false));
    await Promise.all([t.waitForNavigation({ waitUntil: 'load' }), t.click('#basla')]);
    kontrol('Hikâyelere başla → hikâye sayfası', true, /\/el\d\/$/.test(new URL(t.url()).pathname));
    await t.goto(`${ADRES}/v/${KOD_HEPSI}`, { waitUntil: 'load' });
    kontrol('ikinci açılışta doğrudan hikâye', false, t.url().includes('baslarken'));
    await t.click('#moduller');
    await t.waitForSelector('.va-satir', { timeout: 10000 });
    if (process.env.EKRAN) await t.screenshot({ path: `${process.env.EKRAN}/moduller.png` });
    await Promise.all([t.waitForNavigation({ waitUntil: 'load' }), t.click('#va-baslarken')]);
    kontrol('Hikâyeler → Başlarken yeniden açılıyor; düğme "Hikâyelere dön"', 'Hikâyelere dön', await t.$eval('#basla', b => b.textContent.trim()));
    await baglam.close();
  }

  console.log('i3) Hikâye sonu: materyalsiz hikâyelerde uyarı ve materyal kutusu yok');
  for (const [h, uyari, kart] of ['el2', 'el3', 'el4', 'el5', 'el6'].map(h => [h, '', 0])) {
    const p4 = await tarayici.newPage();
    await p4.setViewport({ width: 390, height: 844, isMobile: true, hasTouch: true });
    await p4.goto(`${ADRES}/v/${KOD_HEPSI}/${h}/`, { waitUntil: 'load' });
    await p4.evaluate('i = STEPS.length - 1; render();');
    await p4.waitForSelector('#va-sonraki', { timeout: 10000 });
    const metin = await p4.evaluate(() => (document.querySelector('.va-uyari p') || {}).textContent || '');
    kontrol(`${h}: uyarı kutusu`, true, uyari ? metin.includes(uyari) : metin === '');
    kontrol(`${h}: kart görseli sayısı`, kart, (await p4.$$('.va-materyaller .va-kucuk')).length);
    kontrol(`${h}: materyal kutusu`, kart > 0, !!(await p4.$('.va-materyaller')));
    if (process.env.EKRAN) await p4.screenshot({ path: `${process.env.EKRAN}/${h}.png`, fullPage: true });
    await p4.close();
  }

  console.log('j) Ana ekrana eklenebilirlik (Chrome\'un kendi denetimi)');
  {
    const p2 = await tarayici.newPage();
    await p2.goto(`${ADRES}/v/${KOD}/el1/`, { waitUntil: 'load' });
    kontrol('sayfada velinin kendi uygulama tanımı', `/v/${KOD}/manifest.webmanifest`,
      await p2.$eval('link[rel=manifest]', l => l.getAttribute('href')));
    const oturum = await p2.createCDPSession();
    const sonuc = await oturum.send('Page.getInstallabilityErrors');
    kontrol('Chrome ana ekrana eklemeye engel bir sorun bulmadı', '',
      sonuc.installabilityErrors.map(h => h.errorId).join(', '));
    const tanim = await oturum.send('Page.getAppManifest');
    kontrol('Chrome uygulama tanımını hatasız okudu', '', (tanim.errors || []).map(h => h.message).join(' | '));
    await p2.close();
  }

  kontrol('dışarıdaki hiçbir sunucuya istek gitmedi (Google dahil)', '', [...new Set(disIstekler)].join(', '));
  kontrol('sayfada yakalanmamış JavaScript hatası yok', '', sayfaHatalari.join(' | '));
  kontrol('reddedilen kayıt isteği yok', '', kayitlar.filter(k => k.durum !== 204).map(k => `${k.yol} ${k.durum}`).join(', '));
} catch (h) {
  console.log(`::error::Tarayıcı testi yarıda kaldı: ${h.message}`);
  hata = 1;
} finally {
  await tarayici.close();
}
process.exit(hata);
