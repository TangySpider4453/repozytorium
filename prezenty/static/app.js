"use strict";
const $ = s => document.querySelector(s);
const MIESIACE = ["stycznia", "lutego", "marca", "kwietnia", "maja", "czerwca", "lipca", "sierpnia", "września",
  "października", "listopada", "grudnia"];
const ZAMEK = '<svg class="kafel-zamek" viewBox="0 0 24 24" aria-hidden="true"><rect x="5" y="11" width="14" height="10" rx="2.5" fill="none" stroke="currentColor" stroke-width="2"/><path d="M8 11V8a4 4 0 0 1 8 0v3" fill="none" stroke="currentColor" stroke-width="2"/></svg>';
let S = null, zajawkaT = null;                 // stan z /api/stan
const parametry = new URLSearchParams(location.search);
const jakOna = parametry.get("ona") === "1";   // admin: „zobacz jak u niej” (jak podgląd ogłoszenia w OLX)
const testowy = parametry.get("test") === "1";   // admin: wszystko odblokowane, do testowania gier i wyglądu
const symulacja = (q => q.toString() ? "?" + q : "")(new URLSearchParams(
  [...(parametry.get("dzien") ? [["dzien", parametry.get("dzien")]] : []), ...(jakOna ? [["ona", "1"]] : []), ...(testowy ? [["test", "1"]] : [])]));

const esc = t => String(t ?? "").replace(/[&<>"']/g, c => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c]));
const odmiana = (n, a, b, c) => n === 1 ? a : (n % 10 >= 2 && n % 10 <= 4 && (n % 100 < 10 || n % 100 >= 20) ? b : c);
const dataPl = iso => { const d = new Date(iso + "T12:00:00"); return `${d.getDate()} ${MIESIACE[d.getMonth()]}`; };
const standalone = () => window.matchMedia("(display-mode: standalone)").matches || navigator.standalone === true;
const iOS = () => /iPad|iPhone|iPod/.test(navigator.userAgent) || (navigator.platform === "MacIntel" && navigator.maxTouchPoints > 1);

// ---------------------------------------------------------------- dane
async function wczytaj() {
  const r = await fetch("/api/stan" + symulacja, { cache: "no-store" });
  if (r.status === 401) { $("#zamek").classList.remove("ukryte"); $("#aplikacja").classList.add("ukryte"); return; }
  S = await r.json();
  S.skos = Date.parse(S.teraz) - Date.now();             // różnica zegara telefonu i Pi
  if (S.test) S.adwent.kafelki.forEach(k => { k.otwarte = false; });   // w teście każdy dzień jak nowy
  ustawPolnoc();
  $("#zamek").classList.add("ukryte");
  $("#aplikacja").classList.remove("ukryte");
  rysujStart();
  rysujAdwent();
  plakietka(S.adwent.nieotwarte);
  rysujZegar();
}

// ---------------------------------------------------------------- zmieniacz czasu (tylko podglądy admina)
function rysujZegar() {
  document.querySelector(".zegar")?.remove();
  if (!S.podglad) return;
  const dzis = S.dzis, rok = S.adwent.rok;
  const przesun = n => { const d = new Date(dzis + "T12:00:00"); d.setDate(d.getDate() + n); return d.toISOString().slice(0, 10); };
  const idz = q => { location.href = "/?" + q + location.hash; };
  const tryb = S.test && !S.symulacja ? "🔓 wszystko odblokowane" : `jak u niej · ${dataPl(dzis)}${S.symulacja ? "" : " (dziś)"}`;
  document.body.insertAdjacentHTML("beforeend", `<div class="zegar">
    <button type="button" data-q="-1" aria-label="Dzień wcześniej">◀</button>
    <label class="zegar-data"><span>${tryb}</span><input type="date" value="${dzis}" min="${rok}-11-25" max="${rok}-12-31"></label>
    <button type="button" data-q="1" aria-label="Dzień później">▶</button>
    <button type="button" data-q="7" class="maly">+7</button>
    <button type="button" data-q="test" class="maly" title="Wszystko odblokowane">🔓</button>
  </div>`);
  document.body.classList.add("z-zegarem");
  const z = document.querySelector(".zegar");
  z.addEventListener("click", e => {
    const b = e.target.closest("button");
    if (!b) return;
    if (b.dataset.q === "test") return idz("test=1");
    idz(`ona=1&dzien=${przesun(+b.dataset.q)}`);
  });
  z.querySelector("input").addEventListener("change", e => { if (e.target.value) idz(`ona=1&dzien=${e.target.value}`); });
}

function plakietka(n) {
  if (!navigator.setAppBadge) return;
  (n > 0 ? navigator.setAppBadge(n) : navigator.clearAppBadge()).catch(() => {});
}

// ---------------------------------------------------------------- ekran główny
function rysujStart() {
  document.title = S.tytul || "Dla Ciebie";
  const h = new Date().getHours();
  const pora = h < 5 ? "Dobranoc" : h < 12 ? "Dzień dobry" : h < 18 ? "Cześć" : "Dobry wieczór";
  $("#powitanie-etykieta").textContent = S.tytul || "Dla Ciebie";
  $("#powitanie").textContent = S.imie ? `${pora}, ${S.imie}` : pora;
  const a = S.adwent, dzis = a.kafelki.find(k => k.status === "dzis");
  const przed = a.kafelki.every(k => k.status === "wkrotce");
  let opis;
  if (przed) {
    const dni = Math.min(...a.kafelki.map(k => k.za_dni));
    opis = `Pierwsze okienko za ${dni} ${odmiana(dni, "dzień", "dni", "dni")}.`;
  } else if (dzis && !dzis.otwarte) opis = `Dzisiejsze okienko (nr ${dzis.nr}) czeka na Ciebie ✨`;
  else if (dzis) opis = `Dzisiejsze okienko otwarte. Jutro kolejne!`;
  else opis = "Wszystkie okienka już się otworzyły 🎄";
  $("#karta-adwent-opis").textContent = opis;
  $("#karta-adwent-stan").textContent = `${a.otwartych} / 24 otwartych`;
  $("#karta-adwent-pasek").style.width = `${a.otwartych / 24 * 100}%`;
  rysujInfo();
}

function rysujInfo() {
  const el = $("#karty-info");
  el.innerHTML = "";
  if (S.test) el.insertAdjacentHTML("beforeend",
    `<div class="info info-test"><div class="info-ikona">🧪</div><div class="info-tekst"><b>Tryb testowy</b>: wszystkie dni odblokowane,
      każdy za każdym razem jak nowy (kłódka, kluczyk, gra). Nic się nie zapisuje do jej statystyk.</div>
    <a class="przycisk" href="/admin">Panel</a></div>`);
  else if (S.jak_ona || S.symulacja) el.insertAdjacentHTML("beforeend",
    `<div class="info"><div class="info-ikona">👀</div><div class="info-tekst"><b>${S.jak_ona ? "Tak to widzi ona" : "Podgląd admina"}</b>` +
    `${S.symulacja ? ` jakby był ${dataPl(S.dzis)}` : ""}. Twoje otwarcia się nie liczą.</div>
    <a class="przycisk" href="/admin">Panel</a></div>`);
  if (S.jak_ona || S.test) return;  // w podglądzie bez próśb o powiadomienia (to Twoje urządzenie)
  if (iOS() && !standalone()) {
    el.insertAdjacentHTML("beforeend", `<div class="info"><div class="info-ikona">📲</div><div class="info-tekst">
      <b>Dodaj mnie do ekranu początkowego</b>: stuknij <b>Udostępnij</b> (kwadrat ze strzałką) i wybierz
      <b>Do ekranu początkowego</b>. Wtedy dostaniesz powiadomienie, gdy otworzy się nowe okienko.</div></div>`);
    return;
  }
  if (!("Notification" in window) || !("serviceWorker" in navigator) || !("PushManager" in window)) return;
  if (Notification.permission === "granted") { zapiszPush(false); return; }
  if (Notification.permission === "denied") return;
  el.insertAdjacentHTML("beforeend", `<div class="info"><div class="info-ikona">🔔</div><div class="info-tekst">
    <b>Włącz powiadomienia</b>, żeby wiedzieć, kiedy otwiera się nowe okienko.</div>
    <button class="przycisk" id="wlacz-push" type="button">Włącz</button></div>`);
  $("#wlacz-push").onclick = () => zapiszPush(true);
}

async function zapiszPush(pytaj) {
  try {
    if (pytaj && (await Notification.requestPermission()) !== "granted") return rysujInfo();
    const reg = await navigator.serviceWorker.ready;
    let sub = await reg.pushManager.getSubscription();
    if (!sub) {
      const k = S.vapid.replace(/-/g, "+").replace(/_/g, "/");
      const klucz = Uint8Array.from(atob(k + "=".repeat((4 - k.length % 4) % 4)), c => c.charCodeAt(0));
      sub = await reg.pushManager.subscribe({ userVisibleOnly: true, applicationServerKey: klucz });
    }
    await fetch("/api/push", { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify(sub) });
    if (pytaj) rysujInfo();
  } catch (e) { console.warn("push", e); }
}

// ---------------------------------------------------------------- północ: nowe okienko dokładnie o 00:00
const ruch = () => !matchMedia("(prefers-reduced-motion: reduce)").matches;
const terazPi = () => Date.now() + (S ? S.skos : 0);
const polnoc = () => Date.parse(`${S.dzis}T00:00:00${S.teraz.slice(-6)}`) + 86400000;   // następna doba wg czasu w Polsce
let budzik = null;
function ustawPolnoc() {
  clearTimeout(budzik);
  if (S.symulacja) return;
  const za = polnoc() - terazPi();
  if (za > 0 && za < 2 * 86400000) budzik = setTimeout(wczytaj, za + 800);
}
const hms = ms => { const t = Math.max(0, Math.ceil(ms / 1000)); return `${Math.floor(t / 3600)}:${String(Math.floor(t / 60) % 60).padStart(2, "0")}:${String(t % 60).padStart(2, "0")}`; };
setInterval(() => {
  if (!S || document.hidden) return;
  document.querySelectorAll("[data-odlicz]").forEach(el => { el.textContent = "za " + hms(polnoc() - terazPi()); });
}, 1000);

// ---------------------------------------------------------------- kalendarz
function kafel(k, i) {
  const opoz = `style="animation-delay:${Math.min(i, 24) * 25}ms"`;
  if (k.status === "dzis") {
    const nowy = !k.otwarte;
    const swiezy = !S.symulacja && localStorage.getItem("ostatni_dzis") !== String(k.nr);   // pierwszy raz widzi ten dzień
    if (swiezy) localStorage.setItem("ostatni_dzis", k.nr);
    return `<button class="kafel kafel-dzis ${nowy ? "nowy" : ""} ${swiezy && ruch() ? "swiezy" : ""}" data-nr="${k.nr}" ${opoz} type="button">
      <span class="kafel-plakietka">${nowy ? "DZIŚ · OTWÓRZ" : "DZIŚ"}</span>
      <span class="kafel-emoji">${k.otwarte ? esc(k.emoji) : "🎁"}</span>
      <span class="kafel-nr">${k.nr}</span>
      <span class="kafel-dol">${k.otwarte ? `<b>${esc(k.tytul)}</b>Stuknij, żeby zobaczyć jeszcze raz` : `<b>Twoje dzisiejsze okienko</b>${dataPl(k.data)}`}</span>
    </button>`;
  }
  if (k.status === "wkrotce" && S.test)
    return `<button class="kafel kafel-minione kafel-test" data-nr="${k.nr}" ${opoz} type="button">
      <span class="kafel-emoji">${esc(k.emoji || "🎁")}</span><span class="kafel-nr">${k.nr}</span>
      <span class="kafel-dol">🧪 ${esc(k.tytul || "test")}${k.gra ? " · gra" : ""}</span></button>`;
  if (k.status === "wkrotce") {
    const za = k.za_dni === 1 ? "jutro" : `za ${k.za_dni} ${odmiana(k.za_dni, "dzień", "dni", "dni")}`;
    const licz = k.za_dni === 1 && !S.symulacja;          // jutrzejsze: odliczanie do północy
    return `<button class="kafel kafel-wkrotce" data-nr="${k.nr}" data-wkrotce ${opoz} type="button" aria-label="Okienko ${k.nr}, ${za}">
      ${ZAMEK}<span class="kafel-nr">${k.nr}</span><span class="kafel-dol" ${licz ? "data-odlicz" : ""}>${licz ? "za " + hms(polnoc() - terazPi()) : za}</span></button>`;
  }
  return `<button class="kafel kafel-minione ${k.otwarte ? "" : "nieotwarte"}" data-nr="${k.nr}" ${opoz} type="button">
    <span class="kafel-emoji">${k.otwarte ? esc(k.emoji) : "🎁"}</span><span class="kafel-nr">${k.nr}</span>
    <span class="kafel-dol">${k.otwarte ? esc(k.tytul) : "nieotwarte!"}</span></button>`;
}

function rysujAdwent() {
  const a = S.adwent;
  $("#rok").textContent = a.rok;
  const grupy = [["dzis", "Dzisiaj", ""], ["wkrotce", "Wkrótce", "otwierają się po kolei"], ["minione", "Minione", ""]];
  let i = 0;
  $("#sekcje").innerHTML = grupy.map(([st, nazwa, opis]) => {
    const lista = a.kafelki.filter(k => k.status === st);
    if (!lista.length) return "";
    const ile = st === "minione" ? `<small>${lista.filter(k => k.otwarte).length} z ${lista.length} otwartych</small>` : opis ? `<small>${opis}</small>` : "";
    return `<section class="sekcja"><h2 class="sekcja-tytul">${nazwa}${ile}</h2>
      <div class="siatka">${lista.map(k => kafel(k, i++)).join("")}</div></section>`;
  }).join("");
  const przed = a.kafelki.every(k => k.status === "wkrotce");
  $("#odliczanie").classList.toggle("ukryte", !przed);
  if (przed) odliczaj();
}

let licznik = null;
function odliczaj() {
  clearInterval(licznik);
  const cel = new Date(S.adwent.start).getTime();
  const krok = () => {
    let s = Math.max(0, Math.floor((cel - Date.now()) / 1000));
    if (s === 0) { clearInterval(licznik); return wczytaj(); }
    const d = Math.floor(s / 86400); s %= 86400;
    const g = Math.floor(s / 3600); s %= 3600;
    const m = Math.floor(s / 60); s %= 60;
    $("#odliczanie-liczby").innerHTML = [[d, odmiana(d, "dzień", "dni", "dni")], [g, "godz."], [m, "min"], [s, "sek"]]
      .map(([n, j]) => `<div><b>${String(n).padStart(2, "0")}</b><span>${j}</span></div>`).join("");
  };
  krok();
  licznik = setInterval(krok, 1000);
}

$("#sekcje").addEventListener("click", e => {
  const b = e.target.closest(".kafel");
  if (!b) return;
  otworz(+b.dataset.nr);
});

const KLODKA = `<svg class="klodka" viewBox="0 0 64 80" aria-hidden="true">
  <defs><linearGradient id="kl-zl" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#fbe3a8"/><stop offset=".55" stop-color="#e2b25e"/><stop offset="1" stop-color="#a8742c"/></linearGradient></defs>
  <path class="klodka-palak" d="M16 36V24a16 16 0 0 1 32 0v12" fill="none" stroke="#d9a955" stroke-width="7" stroke-linecap="round"/>
  <rect x="6" y="34" width="52" height="42" rx="10" fill="url(#kl-zl)" stroke="#8a5a1c" stroke-width="1.5"/>
  <circle cx="32" cy="51" r="6" fill="#4a2a0c"/><path d="M29 54h6l-1.5 11h-3z" fill="#4a2a0c"/></svg>`;
const KLUCZ_KSZTALT = g => `<circle cx="20" cy="86" r="16" fill="none" stroke="${g}" stroke-width="9"/>
  <path d="M20 2v66" stroke="${g}" stroke-width="9" stroke-linecap="round"/><circle cx="20" cy="66" r="7" fill="${g}"/>`;
const KLUCZ = `<div class="klucz">
  ${Array.from({ length: 7 }, (_, i) => `<svg class="klucz-bok" data-w="${(i + 1) / 7}" style="--w:${(i + 1) / 7}" viewBox="0 0 40 110" aria-hidden="true">${KLUCZ_KSZTALT(i < 6 ? "#7a4c14" : "#5a360c")}</svg>`).reverse().join("")}
  <svg class="klucz-przod" viewBox="0 0 40 110" aria-hidden="true">
    <defs><linearGradient id="kz-zl" x1="0" y1="0" x2="1" y2="0"><stop offset="0" stop-color="#b98536"/><stop offset=".45" stop-color="#fff1c4"/><stop offset=".6" stop-color="#f0c66e"/><stop offset="1" stop-color="#9c6a24"/></linearGradient></defs>
    ${KLUCZ_KSZTALT("url(#kz-zl)")}
    <path d="M17.5 6v56" stroke="rgba(255,255,255,.6)" stroke-width="2.2" stroke-linecap="round"/><path d="M8 80a13 13 0 0 1 10-9" stroke="rgba(255,255,255,.6)" stroke-width="2.2" fill="none" stroke-linecap="round"/></svg></div>`;

function nakladka(nr) {                 // ciemne tło z prezentem i kłódką
  const o = document.createElement("div");
  o.className = "otwieranie";
  const iskry = Array.from({ length: 18 }, (_, i) => {
    const a = i / 18 * 6.283 + Math.random() * .3, d = 120 + Math.random() * 120;
    return `<i class="iskra" style="--x:${Math.cos(a) * d}px;--y:${Math.sin(a) * d}px"></i>`;
  }).join("");
  o.innerHTML = `<div class="promienie"></div><div class="otw-srodek">
    <div class="prezent-ruch"><div class="hp"><i></i></div>
      <div class="prezent"><div class="prezent-wieko"></div><div class="prezent-pudlo"></div>
        <div class="klodka-miejsce">${KLODKA}${KLUCZ}</div></div></div>
    <p class="otw-napis"><b>Okienko ${nr}</b><span>&nbsp;</span></p></div>
    <div class="blask"></div>${iskry}${S.podglad ? `<button class="pomin" type="button">Pomiń ⏭</button>` : ""}`;
  o.querySelector(".pomin")?.addEventListener("click", e => {
    e.stopPropagation();
    o.dataset.pomin = "1";
    o.querySelector(".klodka-miejsce")?.remove();
    o.querySelectorAll(".ludzik-czesci, .bukiet, .bukiet-lot, .dymek-mowy").forEach(e => e.remove());
    o.querySelectorAll(".prezent-ruch, .prezent, .prezent-wieko").forEach(e => { e.getAnimations().forEach(a => a.cancel()); e.style.animation = ""; });
    o.classList.remove("gra-ludzik");
    o.pomin?.();
  });
  document.body.appendChild(o);
  document.body.style.overflow = "hidden";
  return o;
}

async function kluczyk(o) {             // kluczyk wjeżdża, przekręca się, kłódka odskakuje i spada
  const kl = o.querySelector(".klucz"), kd = o.querySelector(".klodka"), pal = o.querySelector(".klodka-palak");
  if (!kl || !ruch()) { o.querySelector(".klodka-miejsce")?.remove(); return; }
  o.querySelector(".otw-napis span").textContent = "🗝️";
  await czekaj(350);
  await kl.animate([{ transform: "translate(-50%, 160px) rotate(-25deg)", opacity: 0 }, { transform: "translate(-50%, 22px) rotate(0)", opacity: 1, offset: .75 },
    { transform: "translate(-50%, 0) rotate(0)", opacity: 1 }], { duration: 700, easing: "cubic-bezier(.2,.8,.3,1)", fill: "forwards" }).finished;
  // przekręcenie: przód się zwęża, spod niego wychodzi ciemny bok (grubość kluczyka) → wygląda jak obrót w 3D
  const przod = kl.querySelector(".klucz-przod"), boki = [...kl.querySelectorAll(".klucz-bok")];
  // fizyka obrotu o kąt θ: obie warstwy zwężają się tak samo (cos θ), bok wysuwa się o grubość klucza (sin θ)
  const GR = 7, kroki = 10, MAX = 75 * Math.PI / 180;
  const klatki = w => Array.from({ length: kroki + 1 }, (_, i) => {
    const th = MAX * i / kroki, c = Math.cos(th), s = Math.sin(th);
    return w !== "przod" ? { transform: `translate(${(w * (1.5 + s * GR) - s * GR / 2).toFixed(2)}px, ${w.toFixed(2)}px) scaleX(${c.toFixed(3)})` }
      : { transform: `translateX(${(-s * GR / 2).toFixed(2)}px) scaleX(${c.toFixed(3)})`, filter: `brightness(${(1 - .25 * s).toFixed(2)})` };
  });
  const obr = { duration: 460, easing: "ease-in-out", fill: "forwards" };
  boki.forEach(b => b.animate(klatki(+b.dataset.w), obr));   // warstwy boku: pełna grubość, nie podwójny obrys
  await przod.animate(klatki("przod"), obr).finished;
  navigator.vibrate?.(25);
  await pal.animate([{ transform: "translateY(0)" }, { transform: "translateY(-11px)" }], { duration: 180, easing: "cubic-bezier(.3,1.6,.5,1)", fill: "forwards" }).finished;
  await czekaj(220);
  const spad = { duration: 650, easing: "cubic-bezier(.5,0,.8,.6)", fill: "forwards" };
  kl.animate([{ opacity: 1 }, { opacity: 0 }], { duration: 300, fill: "forwards" });
  await o.querySelector(".klodka-miejsce").animate([{ transform: "translate(0,0) rotate(0)", opacity: 1 },
    { transform: "translate(30px, 260px) rotate(40deg)", opacity: 0 }], spad).finished;
  o.querySelector(".klodka-miejsce").remove();
  void kd;
}

function rozpakuj(nr, gra = "", o = null, mowi = "") {   // kłódka → kluczyk → mechanika dnia (stuknięcie albo gra)
  return new Promise(async gotowe => {
    o = o || nakladka(nr);
    const otworz = () => {
      if (o.classList.contains("start")) return;
      o.classList.add("start");
      navigator.vibrate?.([15, 60, 15, 60, 30]);
      gotowe(() => { o.classList.add("koniec"); setTimeout(() => o.remove(), 460); });
    };
    o.pomin = otworz;
    // kluczyk tylko przy pierwszym otwarciu danego dnia (zapamiętane na urządzeniu); w trybie testowym zawsze
    const idKlucza = `klucz_${S.jak_ona ? "ona" : S.podglad ? "admin" : "ty"}_${S.adwent.rok}_${S.reset || 0}_${nr}`;
    if (!S.test && !S.symulacja && localStorage.getItem(idKlucza)) o.querySelector(".klodka-miejsce")?.remove();
    else { await kluczyk(o).catch(() => o.querySelector(".klodka-miejsce")?.remove()); if (!S.test && !S.symulacja) localStorage.setItem(idKlucza, "1"); }
    if (o.dataset.pomin) return otworz();
    if (gra) o.classList.add("gra-" + gra);
    o.querySelector(".otw-napis span").textContent = "Stuknij w prezent, żeby go otworzyć";   // gra to niespodzianka
    if (gra === "ucieka") return graUcieka(o, otworz);
    if (gra === "ludzik") return graLudzik(o, otworz, mowi);
    o.addEventListener("click", otworz);
  });
}

// przyszły dzień: prezent z kłódką; stukanie kiwa kłódką, ale nie otwiera; o północy sam się odblokowuje
function zamkniety(k) {
  const o = nakladka(k.nr);
  o.classList.add("zablokowany");
  o.insertAdjacentHTML("beforeend", `<button class="otw-x" type="button" aria-label="Zamknij">✕</button>`);
  const napis = o.querySelector(".otw-napis span"), kd = o.querySelector(".klodka-miejsce"), prezent = o.querySelector(".prezent");
  const docinki = ["Jeszcze zamknięte 🔒", "Kłódka ani drgnie 😄", "Cierpliwości 💗", "Kluczyk przyjdzie o północy 🗝️", "Nic z tego!", "Jeszcze trochę…"];
  const cel = k.za_dni === 1 && !S.symulacja ? polnoc() : null;
  let stuk = 0, docinek = 0, koniec = false;
  const opis = () => cel ? `Otworzy się o północy · za ${hms(cel - terazPi())}` : `Otworzy się ${dataPl(k.data)} · za ${k.za_dni} ${odmiana(k.za_dni, "dzień", "dni", "dni")}`;
  napis.textContent = opis();
  const zamknij = () => { koniec = true; clearInterval(zegar); o.classList.add("koniec"); document.body.style.overflow = ""; setTimeout(() => o.remove(), 460); };
  const zegar = setInterval(async () => {
    if (koniec) return;
    if (Date.now() > docinek) napis.textContent = opis();
    if (cel && terazPi() >= cel) {                 // północ przy otwartym oknie: odblokowanie na żywo
      koniec = true; clearInterval(zegar);
      o.querySelector(".otw-x").remove();
      o.classList.remove("zablokowany");
      await wczytaj();
      const k2 = S.adwent.kafelki.find(x => x.nr === k.nr);
      if (k2?.status === "dzis") otworz(k.nr, o);
      else { koniec = false; zamknij(); }
    }
  }, 500);
  o.querySelector(".otw-x").onclick = e => { e.stopPropagation(); zamknij(); };
  o.addEventListener("click", e => { if (!koniec && !e.target.closest(".prezent")) zamknij(); });
  prezent.addEventListener("click", () => {
    if (koniec) return;
    stuk++;
    navigator.vibrate?.(15);
    kd.animate([{ transform: "rotate(0)" }, { transform: "rotate(-16deg)" }, { transform: "rotate(12deg)" }, { transform: "rotate(-7deg)" },
      { transform: "rotate(3deg)" }, { transform: "rotate(0)" }], { duration: 700, easing: "ease-out" });
    prezent.animate([{ transform: "scale(1)" }, { transform: "scale(.96)" }, { transform: "scale(1)" }], { duration: 180 });
    if (stuk % 2 === 0) { napis.textContent = docinki[(stuk / 2 - 1) % docinki.length]; docinek = Date.now() + 1800; }
  });
}

// ---------------------------------------------------------------- głosówka w okienku
const mmss = s => `${Math.floor(s / 60)}:${String(Math.floor(s % 60)).padStart(2, "0")}`;
function ustawGlosowke(d) {
  const g = $("#okno-glos"), au = $("#okno-glos-audio"), fala = $("#okno-glos-fala"), czas = $("#okno-glos-czas");
  au.pause();
  g.classList.toggle("ukryte", !d.glosowka);
  g.classList.remove("gra");
  if (!d.glosowka) { au.removeAttribute("src"); return; }
  au.src = "/pliki/" + encodeURIComponent(d.glosowka);
  const dl = +d.glosowka_s || 0;
  const slupki = String(d.glosowka_fala || "").split(",").map(Number).filter(Boolean);
  const wys = slupki.length ? slupki : Array.from({ length: 44 }, (_, i) => 3 + Math.round(5 * Math.abs(Math.sin(i * 1.7))));
  fala.innerHTML = wys.map(h => `<i style="height:${Math.max(12, h * 10)}%"></i>`).join("");
  const kreski = [...fala.children];
  czas.textContent = mmss(dl);
  const postep = () => {
    const D = au.duration && isFinite(au.duration) ? au.duration : dl, ul = D ? au.currentTime / D : 0;
    kreski.forEach((k, i) => k.classList.toggle("gral", i / kreski.length < ul));
    czas.textContent = au.paused && !au.currentTime ? mmss(D) : mmss(au.currentTime);
  };
  au.ontimeupdate = postep;
  au.onended = () => { g.classList.remove("gra"); au.currentTime = 0; postep(); };
  au.onpause = () => g.classList.remove("gra");
  au.onplay = () => { $("#okno-muz-audio")?.pause(); g.classList.add("gra"); };
  g.querySelector(".glos-graj").onclick = () => au.paused ? au.play().catch(() => {}) : au.pause();
  fala.onclick = e => {
    const r = fala.getBoundingClientRect(), D = au.duration && isFinite(au.duration) ? au.duration : dl;
    if (!D) return;
    au.currentTime = Math.max(0, Math.min(1, (e.clientX - r.left) / r.width)) * D;
    if (au.paused) au.play().catch(() => {});
  };
  postep();
}

// ---------------------------------------------------------------- muzyka w okienku (odtwarzacz z płytą)
function ustawMuzyke(d) {
  const m = $("#okno-muz"), au = $("#okno-muz-audio"), pasek = $("#okno-muz-pasek");
  au.pause();
  m.classList.toggle("ukryte", !d.muzyka);
  m.classList.remove("gra");
  if (!d.muzyka) { au.removeAttribute("src"); return; }
  au.src = "/pliki/" + encodeURIComponent(d.muzyka);
  $("#okno-muz-tytul").textContent = d.muzyka_tytul || "Piosenka";
  const dl = +d.muzyka_s || 0;
  const D = () => au.duration && isFinite(au.duration) ? au.duration : dl;
  const postep = () => {
    const ul = D() ? Math.min(1, au.currentTime / D()) : 0;
    $("#okno-muz-postep").style.width = ul * 100 + "%";
    $("#okno-muz-kulka").style.left = ul * 100 + "%";
    $("#okno-muz-teraz").textContent = mmss(au.currentTime);
    $("#okno-muz-dl").textContent = mmss(D());
  };
  au.ontimeupdate = postep;
  au.onloadedmetadata = postep;
  au.onended = () => { m.classList.remove("gra"); au.currentTime = 0; postep(); };
  au.onpause = () => m.classList.remove("gra");
  au.onplay = () => { $("#okno-glos-audio").pause(); m.classList.add("gra"); };
  m.querySelector(".muz-graj").onclick = () => au.paused ? au.play().catch(() => {}) : au.pause();
  m.querySelector(".plyta").onclick = m.querySelector(".muz-graj").onclick;
  const skocz = e => {
    const r = pasek.getBoundingClientRect(), x = (e.touches ? e.touches[0].clientX : e.clientX);
    if (!D()) return;
    au.currentTime = Math.max(0, Math.min(1, (x - r.left) / r.width)) * D();
    postep();
  };
  pasek.onclick = e => { skocz(e); if (au.paused) au.play().catch(() => {}); };
  pasek.ontouchmove = e => { e.preventDefault(); skocz(e); };
  postep();
}

// ---------------------------------------------------------------- przejście „six seven” (6 → 7, dłonie ważą cyfry)
function intro67(data) {                     // kartka z kalendarza „6” zrywa się, pod nią „7”; obie ważą dłonie
  return new Promise(async gotowe => {
    const dzis = new Date(data + "T12:00:00"), wczoraj = new Date(dzis - 864e5);
    const kartka = d => `<div class="i67-kal"><div class="i67-kal-gora">${d.toLocaleDateString("pl", { month: "long" }).toUpperCase()}</div>
      <b>${d.getDate()}</b><div class="i67-kal-dol">${d.toLocaleDateString("pl", { weekday: "long" })}</div></div>`;
    const o = document.createElement("div");
    o.className = "intro67";
    o.innerHTML = `<div class="i67-blysk"></div>
      <div class="i67-para"><div class="i67-kol prawa">${kartka(dzis)}<span>🫴</span></div><div class="i67-kol lewa">${kartka(wczoraj)}<span>🫴</span></div></div>
      <p class="i67-napis">&nbsp;</p>`;
    document.body.appendChild(o);
    document.body.style.overflow = "hidden";
    let koniec = false;
    if (S.podglad) o.onclick = () => { koniec = true; };
    const L = o.querySelector(".lewa"), P = o.querySelector(".prawa"), napis = o.querySelector(".i67-napis"), blysk = o.querySelector(".i67-blysk");
    const huk = () => { navigator.vibrate?.(40); blysk.animate([{ opacity: .9 }, { opacity: 0 }], { duration: 300 });
      o.animate([{ transform: "translate(0,0)" }, { transform: "translate(-6px,4px)" }, { transform: "translate(5px,-3px)" }, { transform: "translate(0,0)" }], { duration: 220 }); };
    // obie kartki startują na środku, jedna na drugiej (6 na wierzchu)
    const srodek = el => { const r = el.getBoundingClientRect(); return innerWidth / 2 - (r.left + r.width / 2); };
    const dl = srodek(L), dp = srodek(P);
    L.style.transform = `translateX(${dl}px)`; P.style.transform = `translateX(${dp}px)`;
    o.animate([{ opacity: 0 }, { opacity: 1 }], { duration: 250 });
    napis.textContent = `${wczoraj.getDate()} grudnia…`;
    await czekaj(900);
    // zerwanie kartki: szarpnięcie w dół, odlot w lewo z obrotem, ląduje na swoim miejscu
    navigator.vibrate?.(15);
    await L.animate([{ transform: `translateX(${dl}px) rotate(0)` }, { transform: `translateX(${dl}px) translateY(14px) rotate(-4deg)`, offset: .3 },
      { transform: `translateX(${dl * .4 - 40}px) translateY(-40px) rotate(-28deg)`, offset: .7 }, { transform: `translateX(${-dl * .8}px) rotate(-6deg)` }],
      { duration: 650, easing: "cubic-bezier(.3,.7,.3,1)", fill: "forwards" }).finished;
    huk(); napis.textContent = "SIX…";
    await czekaj(500);
    napis.textContent = `${dzis.getDate()} grudnia…`;
    await czekaj(450);
    L.animate([{ transform: `translateX(${-dl * .8}px) rotate(-6deg)` }, { transform: "translateX(0) rotate(0)" }], { duration: 480, easing: "cubic-bezier(.2,.9,.3,1.2)", fill: "forwards" });
    await P.animate([{ transform: `translateX(${dp}px) scale(1)` }, { transform: `translateX(${dp * .5}px) scale(1.12)`, offset: .6 }, { transform: "translateX(0) scale(1)" }],
      { duration: 480, easing: "cubic-bezier(.2,.9,.3,1.2)", fill: "forwards" }).finished;
    huk(); napis.textContent = "SIX… SEVEN!";
    L.style.transform = P.style.transform = "";
    L.getAnimations().forEach(a => a.cancel()); P.getAnimations().forEach(a => a.cancel());
    o.classList.add("dlonie", "waga");
    for (let i = 0; i < 8 && !koniec; i++) { navigator.vibrate?.(12); await czekaj(260); }
    napis.textContent = "🤲 SIX SEVEN 🤲";
    if (!koniec) await czekaj(700);
    o.classList.add("odjazd");
    await czekaj(450);
    o.remove();
    gotowe();
  });
}

// ---------------------------------------------------------------- list w kopercie (pieczęć → klapka → list, pismo odręczne)
function ustawList(d, nr) {
  const w = $("#okno-list"), kop = $("#okno-koperta"), kartka = $("#okno-list-kartka"), tresc = $("#okno-list-tresc"),
    podpis = $("#okno-list-podpis"), hint = $("#okno-list-hint"), piecz = $("#okno-pieczec");
  w.classList.toggle("ukryte", !d.list);
  w.classList.remove("otwarty", "czyta");
  [kop, kartka, piecz, ...kop.children].forEach(e => e.getAnimations().forEach(a => a.cancel()));
  if (!d.list) return;
  const linie = String(d.list).split("\n");
  const pelny = () => {                                  // list już przeczytany: od razu cały
    tresc.innerHTML = linie.map(l => `<p>${esc(l) || "&nbsp;"}</p>`).join("");
    podpis.textContent = d.list_podpis || "";
    w.classList.add("otwarty"); hint.textContent = "";
  };
  const klucz = `list_${S.adwent.rok}_${nr}`;
  if (!S.test && !S.podglad && localStorage.getItem(klucz)) return pelny();
  tresc.innerHTML = `<p>${esc(linie[0])}</p>`; podpis.textContent = ""; hint.textContent = "Stuknij w pieczęć 💌";   // w kopercie widać początek
  let start = false;
  piecz.onclick = async () => {
    if (start) return; start = true; hint.textContent = "";
    navigator.vibrate?.([20, 30, 40]);
    await piecz.animate([{ transform: "translate(-50%,-50%) scale(1)" }, { transform: "translate(-50%,-50%) scale(1.15) rotate(-8deg)" },
      { transform: "translate(-50%,-50%) scale(.9) rotate(6deg)" }, { transform: "translate(-50%,-50%) scale(1.4) rotate(0)", opacity: 0, filter: "blur(2px)" }],
      { duration: 650, easing: "ease-in", fill: "forwards" }).finished;
    if (!ruch()) return czytaj();
    await kop.querySelector(".kop-klapa").animate([{ transform: "rotateX(0)" }, { transform: "rotateX(180deg)" }],
      { duration: 550, easing: "cubic-bezier(.4,0,.2,1)", fill: "forwards" }).finished;
    kop.classList.add("klapa-z-tylu");
    await kartka.animate([{ transform: "translateY(0)" }, { transform: "translateY(-62%)" }],
      { duration: 800, easing: "cubic-bezier(.2,.8,.3,1)", fill: "forwards" }).finished;
    await kop.animate([{ opacity: 1, transform: "translateY(0)" }, { opacity: 0, transform: "translateY(40px) scale(.96)" }],
      { duration: 380, easing: "ease-in", fill: "forwards" }).finished;
    czytaj();
  };
  const czytaj = async () => {
    [kop, kartka, ...kop.children].forEach(e => e.getAnimations().forEach(a => a.cancel()));
    kop.classList.remove("klapa-z-tylu");
    w.classList.add("otwarty", "czyta");
    const k = w.querySelector(".kartka-listu");
    k.animate([{ transform: "scale(.7) rotate(-3deg)", opacity: 0 }, { transform: "scale(1.02) rotate(.5deg)", opacity: 1, offset: .7 },
      { transform: "scale(1) rotate(0)" }], { duration: 650, easing: "cubic-bezier(.2,.8,.3,1)" });
    tresc.innerHTML = "";
    await czekaj(500);
    for (const l of linie) {                             // pisze się linijka po linijce, od lewej do prawej
      const p = document.createElement("p");
      p.innerHTML = esc(l) || "&nbsp;";
      tresc.appendChild(p);
      if (!l.trim()) { await czekaj(250); continue; }
      const t = Math.min(2600, 380 + l.length * 32);
      await p.animate([{ clipPath: "inset(0 100% 0 0)" }, { clipPath: "inset(0 0 0 0)" }], { duration: t, easing: "linear" }).finished;
      const karta = $(".okno-karta"), r = p.getBoundingClientRect(), kr = karta.getBoundingClientRect();   // przewija tylko kartę okienka
      if (r.bottom > kr.bottom - 50) karta.scrollBy({ top: r.bottom - kr.bottom + 90, behavior: "smooth" });
    }
    podpis.textContent = d.list_podpis || "";
    podpis.animate([{ opacity: 0, transform: "translateY(8px) rotate(-4deg)" }, { opacity: 1, transform: "rotate(-4deg)" }], { duration: 700, fill: "forwards" });
    navigator.vibrate?.([30, 60, 30]);
    konfetti(["#c8102e", "#ff6b9d", "#ffd1dc", "#ffffff", "#e9c47d"]);
    w.classList.remove("czyta");
    if (!S.test && !S.podglad) localStorage.setItem(klucz, "1");
  };
}

// ---------------------------------------------------------------- zabawy dnia: pole `zabawa` (balwan | memory | kakao | gwiazdy | choinka | sweterek | puzzle | pierniczki | sloik | kula | kolo | skarpety | quiz | dzwonki | oplatek) + `zabawa_napis` na koniec
const ZABAWY = {};
const doKarty = el => {                                  // przewija tylko kartę okienka, żeby było widać el
  const karta = $(".okno-karta"), r = el.getBoundingClientRect(), kr = karta.getBoundingClientRect();
  if (r.bottom > kr.bottom - 30) karta.scrollBy({ top: r.bottom - kr.bottom + 40, behavior: "smooth" });
};
function ustawZabawe(d, nr) {
  const w = $("#okno-zab"), gra = ZABAWY[d.zabawa];
  w._tok = {};                                           // stara zabawa (inne okienko) przestaje działać
  w.getAnimations({ subtree: true }).forEach(a => a.cancel());
  w.className = gra ? `zabawa zab-${d.zabawa}` : "zabawa ukryte";
  w.innerHTML = gra ? `<div class="zab-scena"></div><p class="zab-hint"></p><div class="zab-napis ukryte"></div>` : "";
  if (!gra) return;
  const tok = w._tok, klucz = `zabawa_${S.adwent.rok}_${nr}`, napis = w.querySelector(".zab-napis"), hint = w.querySelector(".zab-hint");
  gra({
    d, nr, scena: w.querySelector(".zab-scena"),
    zywa: () => w._tok === tok,
    hint: t => { hint.textContent = t; },
    gotowe: !S.test && !S.podglad && !!localStorage.getItem(klucz),   // już raz skończona: od razu stan końcowy
    koniec(kolory, cicho) {
      if (w._tok !== tok) return;
      w.classList.add("skonczona");
      if (d.zabawa_napis) {
        napis.textContent = d.zabawa_napis; napis.classList.remove("ukryte");
        if (!cicho) {
          napis.animate([{ opacity: 0, transform: "translateY(14px) scale(.95)" }, { opacity: 1, transform: "none" }], { duration: 650, easing: "cubic-bezier(.2,.8,.3,1)" });
          setTimeout(() => doKarty(napis), 300);
        }
      }
      if (cicho) return;
      navigator.vibrate?.([30, 60, 30]);
      konfetti(kolory);
      if (!S.test && !S.podglad) localStorage.setItem(klucz, "1");
    },
  });
}

// ⛄ bałwan: każde stuknięcie dokłada kawałek
ZABAWY.balwan = z => {
  z.scena.innerHTML = `<div class="bal-ziemia"></div><div class="bal">
      <i class="b k1"></i><i class="b k2"></i><i class="b k3"></i><i class="b-guz"></i><i class="b-oczy"></i><i class="b-usta"></i>
      <i class="b-nos"></i><i class="b-szal"></i><i class="b-reka l"></i><i class="b-reka p"></i><i class="b-kap">🎩</i></div>
    <div class="b-dymek">Cześć, Tosiu! 👋</div>`;
  const pop = [{ transform: "scale(0)" }, { transform: "scale(1.25)", offset: .6 }, { transform: "scale(1)" }];
  const spad = [{ transform: "translateY(-240px)" }, { transform: "translateY(0) scale(1.08, .86)", offset: .75 }, { transform: "none" }];
  const kroki = [                                        // [co, podpowiedź po, animacja, czas]
    [".k1", "Teraz środek ☝️", [{ transform: "translateX(-200px) rotate(-420deg) scale(.3)" }, { transform: "translateX(6px) rotate(6deg) scale(1)", offset: .85 }, { transform: "none" }], 900],
    [".k2", "I głowa! 🙂", spad, 600],
    [".k3", "Oczy i uśmiech 👀", spad, 600],
    [".b-oczy,.b-usta", "Marchewka 🥕", pop, 400],
    [".b-nos", "Szalik, żeby nie zmarzł 🧣", [{ transform: "scaleX(0)" }, { transform: "scaleX(1.3)", offset: .7 }, { transform: "scaleX(1)" }], 450],
    [".b-szal", "Guziki ⚫", [{ clipPath: "inset(0 100% 0 0)" }, { clipPath: "inset(0 -40% -200% 0)" }], 500],
    [".b-guz", "Kapelusz 🎩", pop, 400],
    [".b-kap", "I rączki 🙌", [{ transform: "translateY(-180px) rotate(-260deg)" }, { transform: "translateY(4px) rotate(-6deg)", offset: .8 }, { transform: "none" }], 850],
    [".b-reka", "", pop, 450],
  ];
  const pokaz = (k, anim) => z.scena.querySelectorAll(k[0]).forEach(e => {
    e.classList.add("jest");
    if (anim) e.animate(k[2], { duration: k[3], easing: "cubic-bezier(.3,1.1,.5,1)" });
  });
  if (z.gotowe) { kroki.forEach(k => pokaz(k, false)); z.scena.classList.add("zywy"); return z.koniec(null, true); }
  z.hint("Stuknij w śnieg, żeby ulepić pierwszą kulę ❄️");
  let i = 0, zajete = false;
  z.scena.onclick = async () => {
    if (zajete || i >= kroki.length) return;
    zajete = true;
    const k = kroki[i++];
    navigator.vibrate?.(15);
    pokaz(k, true);
    z.hint(k[1]);
    await czekaj(Math.min(k[3], 450));
    zajete = false;
    if (i < kroki.length) return;
    await czekaj(450); if (!z.zywa()) return;
    z.scena.classList.add("zywy");
    await czekaj(1000); if (!z.zywa()) return;
    z.koniec(["#ffffff", "#d9efff", "#8cc4f0", "#f07a1a", "#c8102e"]);
  };
};

// 🃏 memory: pary z `zabawa_pary` (linia = "emoji opis")
ZABAWY.memory = z => {
  const pary = String(z.d.zabawa_pary || "❤️ Para!\n⛄ Para!\n🎄 Para!\n🍪 Para!\n☕ Para!\n🎁 Para!").split("\n").map(l => l.trim()).filter(Boolean)
    .slice(0, 8).map(l => { const [e, ...r] = l.split(" "); return { e, opis: r.join(" ") }; });
  const n = pary.length, talia = [...pary.keys(), ...pary.keys()];
  for (let i = talia.length - 1; i > 0; i--) { const j = Math.random() * (i + 1) | 0; [talia[i], talia[j]] = [talia[j], talia[i]]; }
  z.scena.innerHTML = `<div class="mem-siatka">${talia.map(k => `<button class="mem-karta" type="button" data-k="${k}"><span class="mem-in">
    <span class="mem-tyl">💗</span><span class="mem-przod">${esc(pary[k].e)}</span></span></button>`).join("")}</div>`;
  const karty = [...z.scena.querySelectorAll(".mem-karta")];
  if (z.gotowe) { karty.forEach(c => c.classList.add("odkryta", "para")); z.hint("Wszystkie pary znalezione 🏆"); return z.koniec(null, true); }
  z.hint("Odkrywaj po dwie karty i szukaj par 👆");
  let pierwsza = null, blok = false, ruchy = 0, znal = 0;
  karty.forEach(c => c.onclick = async () => {
    if (blok || c.classList.contains("odkryta")) return;
    c.classList.add("odkryta"); navigator.vibrate?.(8);
    if (!pierwsza) { pierwsza = c; return; }
    const a = pierwsza; pierwsza = null; ruchy++; blok = true;
    if (a.dataset.k !== c.dataset.k) {
      z.hint(`Pudło 🙈 Ruchy: ${ruchy} · Pary: ${znal}/${n}`);
      await czekaj(850);
      a.classList.remove("odkryta"); c.classList.remove("odkryta");
      blok = false; return;
    }
    znal++;
    await czekaj(380);
    [a, c].forEach(x => { x.classList.add("para"); x.animate([{ transform: "scale(1)" }, { transform: "scale(1.14)" }, { transform: "scale(1)" }], { duration: 420, easing: "ease-out" }); });
    navigator.vibrate?.([15, 40, 15]);
    z.hint(pary[c.dataset.k].opis || "Para! ✨");
    blok = false;
    if (znal < n) return;
    await czekaj(1800); if (!z.zywa()) return;
    z.hint(`Wszystkie pary w ${ruchy} ${odmiana(ruchy, "ruchu", "ruchach", "ruchach")}! 🏆`);
    z.koniec(["#e9c47d", "#ff6b9d", "#ffffff", "#c8102e", "#f3d595"]);
  });
};

// ☕ kakao: przytrzymaj = nalewa, potem pianki, z pary robi się serce
ZABAWY.kakao = z => {
  z.scena.innerHTML = `<svg class="kak-para" viewBox="0 0 120 110" aria-hidden="true">
      <path class="kak-dym d1" pathLength="1" d="M42 104 C30 84 52 72 40 54 C30 40 46 30 40 14"/>
      <path class="kak-dym d2" pathLength="1" d="M78 104 C90 84 68 72 80 54 C90 40 74 30 80 14"/>
      <path class="kak-serce" pathLength="1" d="M60 98 C22 72 12 44 32 32 C46 24 57 32 60 44 C63 32 74 24 88 32 C108 44 98 72 60 98Z"/></svg>
    <div class="kak-dzbanek"></div><i class="kak-strumien"></i>
    <div class="kak-kubek"><div class="kak-wnetrze"><i class="kak-plyn"></i></div><i class="kak-ucho"></i></div>
    <button class="przycisk kak-btn" type="button">☕ Przytrzymaj, żeby nalać</button>`;
  const q = s => z.scena.querySelector(s), btn = q(".kak-btn"), plyn = q(".kak-plyn"), strumien = q(".kak-strumien"), dzb = q(".kak-dzbanek"), kubek = q(".kak-kubek");
  const GORA = 150, WYS = 130, CEL = 90, PIANKI = 5;
  let poz = 0, leje = false, faza = 0, pianki = 0, tFazy = 0;
  const ustaw = () => { plyn.style.height = poz + "%"; strumien.style.height = Math.max(0, GORA + WYS * (1 - poz / 100) - 78) + "px"; };
  const pianka = (x, anim) => {
    const p = document.createElement("i"); p.className = "kak-pianka";
    p.style.left = x + "%"; p.style.top = (WYS * (1 - poz / 100) - 9) + "px"; p.style.rotate = (Math.random() * 40 - 20 | 0) + "deg";
    kubek.appendChild(p);
    if (anim) p.animate([{ transform: "translateY(-170px)" }, { transform: "translateY(6px)", offset: .7 }, { transform: "translateY(-3px)", offset: .85 }, { transform: "none" }],
      { duration: 700, easing: "ease-in" });
  };
  const para = () => { z.scena.classList.add("para"); btn.classList.add("ukryte"); dzb.classList.add("precz"); };
  if (z.gotowe) { poz = CEL + 2; ustaw(); [18, 36, 52, 66, 30].forEach(x => pianka(x)); para(); return z.koniec(null, true); }
  z.hint("Kubek czeka… nalej do pełna ☕");
  let tPop = 0;
  const krok = t => {
    if (!leje || !z.zywa()) return;
    poz = Math.min(100, poz + Math.min(50, t - (tPop || t)) * .042); tPop = t; ustaw();   // ~2 s do pełna, niezależnie od fps
    if (poz >= CEL) return stop();
    requestAnimationFrame(krok);
  };
  const stop = () => {
    if (!leje) return;
    leje = false; dzb.classList.remove("leje"); strumien.classList.remove("leje");
    if (poz >= CEL) {
      faza = 1; tFazy = Date.now(); navigator.vibrate?.([20, 30, 20]);
      z.hint("Idealnie! 👌 Teraz pianki");
      btn.textContent = `☁️ Dorzuć piankę (0/${PIANKI})`;
      dzb.classList.add("precz");
    } else z.hint("Jeszcze trochę… przytrzymaj dłużej 👆");
  };
  btn.onpointerdown = e => {
    if (faza !== 0) return;
    e.preventDefault(); btn.setPointerCapture?.(e.pointerId);
    leje = true; dzb.classList.add("leje"); strumien.classList.add("leje");
    z.hint("Leję… ☕"); navigator.vibrate?.(10);
    tPop = 0; requestAnimationFrame(krok);
  };
  ["pointerup", "pointercancel", "lostpointercapture"].forEach(ev => btn.addEventListener(ev, stop));
  btn.onclick = async () => {
    if (faza !== 1 || Date.now() - tFazy < 500) return;
    pianki++; navigator.vibrate?.(10);
    pianka([40, 12, 64, 26, 52][pianki - 1] + Math.random() * 6, true);
    btn.textContent = `☁️ Dorzuć piankę (${pianki}/${PIANKI})`;
    if (pianki < PIANKI) { z.hint(pianki === 1 ? "Mmm… jeszcze 😋" : "Więcej! ☁️"); return; }
    faza = 2; z.hint("Uwaga, paruje… 👀");
    await czekaj(700); if (!z.zywa()) return;
    para();
    await czekaj(3200); if (!z.zywa()) return;
    z.hint("");
    z.koniec(["#a0643a", "#ffd1dc", "#ffffff", "#f3d595", "#ff8fb1"]);
  };
};

// ✨ gwiazdozbiór: połącz gwiazdy 1 → 12, wychodzi serce, potem spadająca gwiazda
ZABAWY.gwiazdy = z => {
  const N = 12, P = Array.from({ length: N }, (_, i) => {
    const t = Math.PI + i * 2 * Math.PI / N, x = 16 * Math.sin(t) ** 3, y = 13 * Math.cos(t) - 5 * Math.cos(2 * t) - 2 * Math.cos(3 * t) - Math.cos(4 * t);
    return [150 + x * 7.4, 128 - y * 7.4];
  });
  const tlo = Array.from({ length: 45 }, () => `<circle cx="${Math.random() * 300 | 0}" cy="${Math.random() * 280 | 0}" r="${(Math.random() * 1.1 + .3).toFixed(1)}" style="animation-delay:-${(Math.random() * 3).toFixed(1)}s"/>`).join("");
  z.scena.innerHTML = `<div class="nieb"><svg viewBox="0 0 300 280" aria-hidden="true"><g class="nieb-tlo">${tlo}</g>
      <polygon class="nieb-serce" points="${P.map(p => p.map(v => v.toFixed(1)).join(",")).join(" ")}"/><g class="nieb-linie"></g></svg>
    ${P.map(([x, y], i) => `<button class="gw" type="button" style="left:${(x / 3).toFixed(2)}%;top:${(y / 2.8).toFixed(2)}%" data-i="${i}" aria-label="Gwiazda ${i + 1}"><i></i><span>${i + 1}</span></button>`).join("")}
    <i class="spadajaca"></i></div>`;
  const nieb = z.scena.querySelector(".nieb"), linie = z.scena.querySelector(".nieb-linie"), gw = [...z.scena.querySelectorAll(".gw")];
  const linia = (a, b, anim) => {
    const l = document.createElementNS("http://www.w3.org/2000/svg", "line");
    [["x1", P[a][0]], ["y1", P[a][1]], ["x2", P[b][0]], ["y2", P[b][1]]].forEach(([k, v]) => l.setAttribute(k, v.toFixed(1)));
    l.setAttribute("pathLength", "1");
    linie.appendChild(l);
    if (anim) l.animate([{ strokeDashoffset: 1 }, { strokeDashoffset: 0 }], { duration: 380, easing: "ease-out", fill: "forwards" });
  };
  if (z.gotowe) { gw.forEach(g => g.classList.add("zap")); P.forEach((_, k) => linia(k, (k + 1) % N)); nieb.classList.add("serce"); return z.koniec(null, true); }
  gw[0].classList.add("nast");
  z.hint(`Połącz gwiazdy po kolei: 1 → ${N} ✨`);
  let i = 0;
  gw.forEach(g => g.onclick = async () => {
    const k = +g.dataset.i;
    if (k !== i) {
      if (i < N && !g.classList.contains("zap")) {
        g.animate([{ transform: "none" }, { transform: "translateX(-5px)" }, { transform: "translateX(5px)" }, { transform: "none" }], { duration: 260 });
        z.hint(`Najpierw gwiazda nr ${i + 1} 😉`);
      }
      return;
    }
    g.classList.remove("nast"); g.classList.add("zap"); navigator.vibrate?.(10);
    if (i > 0) linia(i - 1, i, true);
    i++;
    if (i < N) { gw[i].classList.add("nast"); z.hint(i < N - 3 ? `${i}/${N} ✨` : `Jeszcze ${N - i}… 👀`); return; }
    z.hint("");
    await czekaj(400); linia(N - 1, 0, true);
    await czekaj(500); if (!z.zywa()) return;
    nieb.classList.add("serce"); navigator.vibrate?.([20, 40, 20]);
    z.hint("💗 Serce na niebie!");
    await czekaj(1600); if (!z.zywa()) return;
    nieb.classList.add("spada");
    z.hint("🌠 Spadająca gwiazda! Szybko, pomyśl życzenie…");
    await czekaj(3000); if (!z.zywa()) return;
    z.hint("");
    z.koniec(["#ffe9a8", "#ffffff", "#ff9ec4", "#b9a7ff", "#e9c47d"]);
  });
};

// 🎄 choinka: bombki lecą z tacki na drzewko, na koniec gwiazda i światełka
ZABAWY.choinka = z => {
  const MIEJSCA = [[100, 82], [80, 128], [121, 124], [101, 154], [58, 190], [93, 184], [129, 192], [160, 196]];
  const KOL = ["#d62839", "#e9c47d", "#ff8fb1", "#4f8ff7", "#dfe6ee", "#9b5de5", "#2a9d8f", "#f4a261"];
  const luk = (x1, x2, y, s, n) => Array.from({ length: n }, (_, i) => { const t = (i + .5) / n; return [x1 + (x2 - x1) * t, y + s * 4 * t * (1 - t)]; });
  const swiatla = [...luk(70, 130, 86, 9, 4), ...luk(52, 148, 136, 12, 6), ...luk(34, 166, 190, 10, 8)];
  z.scena.innerHTML = `<div class="choin"><svg viewBox="0 0 200 240" aria-hidden="true">
      <rect x="88" y="203" width="24" height="28" rx="3" fill="#6b4423"/>
      <polygon points="100,105 18,208 182,208" fill="#1d7346" stroke="#16613a" stroke-width="2" stroke-linejoin="round"/>
      <polygon points="100,60 38,152 162,152" fill="#238a52" stroke="#1b7343" stroke-width="2" stroke-linejoin="round"/>
      <polygon points="100,20 58,98 142,98" fill="#2aa15e" stroke="#21854c" stroke-width="2" stroke-linejoin="round"/>
      ${swiatla.map(([x, y], i) => `<circle class="sw c${i % 4}" cx="${x.toFixed(1)}" cy="${y.toFixed(1)}" r="3.2" style="animation-delay:-${(i * .37 % 1.4).toFixed(2)}s"/>`).join("")}
    </svg></div>
    <div class="tacka">${KOL.map((k, i) => `<button type="button" data-i="${i}" style="--k:${k}" aria-label="Bombka"></button>`).join("")}<button type="button" class="t-gw" aria-label="Gwiazda">⭐</button></div>`;
  const choin = z.scena.querySelector(".choin"), przyc = [...z.scena.querySelectorAll(".tacka [data-i]")], gwBtn = z.scena.querySelector(".t-gw");
  const lot = (el, skad) => {
    if (!skad) return Promise.resolve();
    const a = skad.getBoundingClientRect(), c = el.getBoundingClientRect();
    const dx = a.left + a.width / 2 - (c.left + c.width / 2), dy = a.top + a.height / 2 - (c.top + c.height / 2);
    return el.animate([{ transform: `translate(${dx}px,${dy}px) scale(1.4)` }, { transform: `translate(${dx * .45}px,${dy * .45 - 60}px) scale(1.25)`, offset: .45 },
      { transform: "translate(0,0) scale(.9)", offset: .85 }, { transform: "none" }], { duration: 700, easing: "cubic-bezier(.35,.1,.3,1)" }).finished;
  };
  const powies = (i, k, skad) => {
    const b = document.createElement("i"); b.className = "bomb"; b.style.setProperty("--k", KOL[k]);
    b.style.left = MIEJSCA[i][0] / 2 + "%"; b.style.top = MIEJSCA[i][1] / 2.4 + "%";
    choin.appendChild(b);
    return lot(b, skad);
  };
  const gwiazda = skad => { const g = document.createElement("i"); g.className = "choin-gw"; g.textContent = "⭐"; choin.appendChild(g); return lot(g, skad); };
  if (z.gotowe) { MIEJSCA.forEach((_, i) => powies(i, i)); gwiazda(); choin.classList.add("swieci"); z.scena.querySelector(".tacka").remove(); return z.koniec(null, true); }
  z.hint("Stuknij w bombkę, a sama poleci na choinkę 🎄");
  let n = 0;
  przyc.forEach(p => p.onclick = async () => {
    if (p.classList.contains("uzyta")) return;
    p.classList.add("uzyta"); navigator.vibrate?.(10);
    await powies(n++, +p.dataset.i, p); if (!z.zywa()) return;
    const wszystkie = przyc.every(x => x.classList.contains("uzyta"));
    if (wszystkie) { gwBtn.classList.add("gotowa"); z.hint("Teraz gwiazda na czubek ⭐"); }
    else z.hint(`Bombki: ${przyc.filter(x => x.classList.contains("uzyta")).length}/${przyc.length} 🎄`);
  });
  gwBtn.onclick = async () => {
    if (!gwBtn.classList.contains("gotowa") || gwBtn.classList.contains("uzyta")) return;
    gwBtn.classList.add("uzyta"); z.hint("");
    await gwiazda(gwBtn); if (!z.zywa()) return;
    choin.classList.add("swieci"); navigator.vibrate?.([20, 40, 20, 40, 60]);
    const tacka = z.scena.querySelector(".tacka");
    tacka.animate([{ opacity: 1 }, { opacity: 0 }], { duration: 300 }).finished.then(() => tacka.remove());
    z.hint("Światełka! ✨");
    await czekaj(1600); if (!z.zywa()) return;
    z.hint("");
    z.koniec(["#d62839", "#e9c47d", "#2aa15e", "#ffffff", "#ff8fb1"]);
  };
};

// lista z `zabawa_lista` (linia = pozycja), „emoji reszta” rozbite na {e, t}
const zabLista = (d, dom) => String(d.zabawa_lista || dom || "").split("\n").map(l => l.trim()).filter(Boolean);
const zabEmoji = l => { const [e, ...r] = l.split(" "); return { e, t: r.join(" ") }; };
const zabPop = (el, ms = 450) => el.animate([{ transform: "scale(0)", opacity: 0 }, { transform: "scale(1.15)", opacity: 1, offset: .6 }, { transform: "none", opacity: 1 }],
  { duration: ms, easing: "cubic-bezier(.3,1.2,.5,1)" });

// 🎨 sweterek: wybierz kolor i stukaj w części swetra
ZABAWY.sweterek = z => {
  const KOL = ["#d62839", "#2aa15e", "#f4f1ea", "#e9c47d", "#ff8fb1", "#4f8ff7", "#6b4423"];
  const CZ = [                                               // [ścieżka, kolor na „gotowe”]
    ["M62 60 Q100 74 138 60 L150 70 L150 196 L50 196 L50 70Z", 0],                // korpus
    ["M50 70 L18 150 L36 158 L52 120Z", 0], ["M150 70 L182 150 L164 158 L148 120Z", 0],   // rękawy
    ["M18 150 L36 158 L31 171 L12 163Z", 2], ["M182 150 L164 158 L169 171 L188 163Z", 2], // mankiety
    ["M62 60 Q100 74 138 60 L128 52 Q100 63 72 52Z", 2],                           // kołnierz
    ["M50 184 L150 184 L150 200 L50 200Z", 2],                                     // ściągacz
    ["M50 100 L150 100 L150 112 L50 112Z", 3],                                     // pasek
    ["M100 168 C70 148 66 128 82 122 C91 119 98 124 100 132 C102 124 109 119 118 122 C134 128 130 148 100 168Z", 4],   // serce
  ];
  z.scena.innerHTML = `<svg class="swe" viewBox="0 0 200 210" aria-hidden="true">${CZ.map(([d], i) => `<path class="swe-cz" data-i="${i}" d="${d}"/>`).join("")}
      <g class="swe-wzor">${[60, 80, 100, 120, 140].map(x => `<text x="${x}" y="95">❄</text>`).join("")}</g></svg>
    <div class="swe-paleta">${KOL.map((k, i) => `<button type="button" data-k="${i}" style="--k:${k}" aria-label="Kolor"></button>`).join("")}</div>`;
  const cz = [...z.scena.querySelectorAll(".swe-cz")], pal = [...z.scena.querySelectorAll(".swe-paleta button")];
  let kol = 0;
  const wybierz = i => { kol = i; pal.forEach((b, j) => b.classList.toggle("wyb", j === i)); };
  wybierz(0);
  if (z.gotowe) { cz.forEach((c, i) => { c.style.fill = KOL[CZ[i][1]]; c.classList.add("ma"); }); z.scena.classList.add("gotowy"); return z.koniec(null, true); }
  z.hint("Wybierz kolor i stukaj w sweterek 🎨");
  pal.forEach((b, i) => b.onclick = () => { wybierz(i); navigator.vibrate?.(5); });
  let po = false;
  cz.forEach(c => c.onclick = async () => {
    if (po) return;
    c.style.fill = KOL[kol]; c.classList.add("ma"); navigator.vibrate?.(8);
    c.animate([{ opacity: .4 }, { opacity: 1 }], { duration: 300 });
    const ile = cz.filter(x => x.classList.contains("ma")).length;
    if (ile < cz.length) { z.hint(`Pokolorowane: ${ile}/${cz.length} 🖌️ (możesz poprawiać)`); return; }
    po = true; z.hint("Gotowe? Jeszcze chwilka… 🧶");
    await czekaj(900); if (!z.zywa()) return;
    z.scena.classList.add("gotowy"); z.hint("Najładniejszy sweterek świata 🧶");
    await czekaj(1300); if (!z.zywa()) return;
    z.koniec(KOL.slice(0, 5));
  });
};

// 🧩 puzzle 3×3 ze zdjęcia `zabawa_obraz`: stuknij dwa kafelki, zamienią się miejscami
ZABAWY.puzzle = z => {
  const N = 3, src = "/pliki/" + encodeURIComponent(z.d.zabawa_obraz || "");
  z.scena.innerHTML = `<div class="puz">${Array.from({ length: N * N }, (_, i) => `<button type="button" class="puz-k" data-i="${i}"></button>`).join("")}</div>`;
  const puz = z.scena.querySelector(".puz"), kaf = [...puz.children];
  let uklad = [...kaf.keys()];                               // uklad[miejsce] = numer kawałka
  if (!z.gotowe) do { for (let i = uklad.length - 1; i > 0; i--) { const j = Math.random() * (i + 1) | 0; [uklad[i], uklad[j]] = [uklad[j], uklad[i]]; } }
    while (uklad.filter((k, i) => k === i).length > 2);
  const img = new Image();
  const rysuj = () => {
    const T = puz.clientWidth / N, sk = Math.max(N * T / img.naturalWidth, N * T / img.naturalHeight);
    const W = img.naturalWidth * sk, H = img.naturalHeight * sk, ox = (W - N * T) / 2, oy = (H - N * T) / 2;
    kaf.forEach((b, m) => {
      const k = uklad[m];
      b.style.backgroundImage = `url("${src}")`; b.style.backgroundSize = `${W}px ${H}px`;
      b.style.backgroundPosition = `${-(k % N) * T - ox}px ${-(k / N | 0) * T - oy}px`;
      b.classList.toggle("dobrze", k === m);
    });
  };
  img.onload = () => { if (z.zywa()) rysuj(); };
  img.src = src;
  if (z.gotowe) { puz.classList.add("ulozone"); return z.koniec(null, true); }
  z.hint("Stuknij dwa kafelki, żeby je zamienić 🧩");
  let wyb = null, ruchy = 0, po = false;
  kaf.forEach((b, m) => b.onclick = async () => {
    if (po) return;
    if (wyb === null) { wyb = m; b.classList.add("wyb"); navigator.vibrate?.(5); return; }
    kaf[wyb].classList.remove("wyb");
    if (wyb === m) { wyb = null; return; }
    [uklad[wyb], uklad[m]] = [uklad[m], uklad[wyb]];
    [kaf[wyb], b].forEach(x => x.animate([{ transform: "scale(.85)" }, { transform: "none" }], { duration: 250, easing: "ease-out" }));
    wyb = null; ruchy++; navigator.vibrate?.(10);
    rysuj();
    const ok = uklad.filter((k, i) => k === i).length;
    if (ok < N * N) { z.hint(`Na miejscu: ${ok}/${N * N} 🧩`); return; }
    po = true; z.hint("");
    await czekaj(300); if (!z.zywa()) return;
    puz.classList.add("ulozone"); navigator.vibrate?.([20, 40, 20]);
    z.hint(`Ułożone w ${ruchy} ${odmiana(ruchy, "ruchu", "ruchach", "ruchach")}! 📸`);
    await czekaj(1200); if (!z.zywa()) return;
    z.koniec(["#ff8fb1", "#ffffff", "#e9c47d", "#ffd1dc", "#c8102e"]);
  });
  addEventListener("resize", () => { if (z.zywa() && img.complete) rysuj(); });
};

// 🍪 pierniczki: składniki do miski → mieszanie → piekarnik → pierniczki z literkami
ZABAWY.pierniczki = z => {
  const SKL = [["🍯", "miód"], ["🥚", "jajko"], ["🌾", "mąka"], ["🧈", "masło"], ["✨", "przyprawa do piernika"]];
  const SERCE = "M30 52 C8 36 0 24 3 13 C6 3 20 0 30 12 C40 0 54 3 57 13 C60 24 52 36 30 52Z";
  const SLOWO = String(z.d.zabawa_lista || "KOCHAM").split("\n")[0].trim().toUpperCase().slice(0, 7) || "KOCHAM";
  z.scena.innerHTML = `<div class="pier-skl">${SKL.map(([e, n], i) => `<button type="button" data-i="${i}" aria-label="${n}">${e}</button>`).join("")}</div>
    <div class="pier-miska"><span class="pier-ciasto"></span>🥣</div>
    <div class="pier-piec"><div class="pier-okno"><i></i></div><span class="pier-czas"></span></div>
    <div class="pier-blacha">${[...SLOWO].map((l, i) => `<span class="pier" style="--i:${i}"><svg viewBox="0 0 60 54" aria-hidden="true"><path d="${SERCE}"/>
      <path class="luk" d="${SERCE}" transform="translate(6 5.4) scale(.8)"/></svg><b>${esc(l)}</b></span>`).join("")}</div>`;
  const q = s => z.scena.querySelector(s), skl = [...z.scena.querySelectorAll(".pier-skl button")], miska = q(".pier-miska"), czas = q(".pier-czas");
  const koncowy = () => { z.scena.className = "zab-scena faza3"; };
  if (z.gotowe) { koncowy(); z.scena.querySelectorAll(".pier").forEach(p => p.classList.add("lukier")); return z.koniec(null, true); }
  z.hint("Wrzuć składniki do miski 👆");
  let ile = 0, miesz = 0, faza = 0;
  skl.forEach(b => b.onclick = async () => {
    if (b.classList.contains("uzyty") || faza) return;
    b.classList.add("uzyty"); navigator.vibrate?.(8);
    const a = b.getBoundingClientRect(), m = miska.getBoundingClientRect(), dx = m.left + m.width / 2 - a.left - a.width / 2, dy = m.top + 20 - a.top - a.height / 2;
    await b.animate([{ transform: "none" }, { transform: `translate(${dx / 2}px,${dy / 2 - 50}px) rotate(160deg)`, offset: .5 },
      { transform: `translate(${dx}px,${dy}px) rotate(320deg) scale(.4)`, opacity: 0 }], { duration: 600, easing: "ease-in", fill: "forwards" }).finished;
    ile++; miska.classList.add("p" + Math.min(ile, 3));
    if (ile < SKL.length) { z.hint(`${SKL[b.dataset.i][1]} ✔️ (${ile}/${SKL.length})`); return; }
    faza = 1; z.hint("Teraz wymieszaj: stukaj w miskę 🥄");
  });
  miska.onclick = async () => {
    if (faza !== 1) return;
    miesz++; navigator.vibrate?.(10);
    miska.animate([{ transform: "rotate(0)" }, { transform: "rotate(-12deg)" }, { transform: "rotate(12deg)" }, { transform: "rotate(0)" }], { duration: 300 });
    if (miesz < 5) { z.hint(["Mieszaj! 🥄", "Jeszcze…", "Pachnie piernikiem 😋", "Ostatni raz!"][miesz - 1]); return; }
    faza = 2; z.scena.classList.add("faza2"); z.hint("Do piekarnika! 🔥");
    for (let s = 3; s > 0; s--) { czas.textContent = `⏲️ ${s}`; await czekaj(900); if (!z.zywa()) return; }
    czas.textContent = "🔔 Ding!"; navigator.vibrate?.([30, 50, 30]);
    await czekaj(700); if (!z.zywa()) return;
    koncowy(); z.hint("Gorące! Stuknij w pierniczki, żeby je polukrować ✍️");
    faza = 3;
  };
  z.scena.querySelectorAll(".pier").forEach(p => p.onclick = async () => {
    if (faza !== 3 || p.classList.contains("lukier")) return;
    p.classList.add("lukier"); navigator.vibrate?.(8); zabPop(p.querySelector("b"), 400);
    const zost = z.scena.querySelectorAll(".pier:not(.lukier)").length;
    if (zost) return;
    faza = 4; z.hint("");
    await czekaj(900); if (!z.zywa()) return;
    z.koniec(["#a0643a", "#ffffff", "#e9c47d", "#d62839", "#ff8fb1"]);
  });
};

// 🫙 słoik: każde stuknięcie wyciąga karteczkę z `zabawa_lista`
ZABAWY.sloik = z => {
  const lista = zabLista(z.d, "Bo tak 💗");
  const KOL = ["#ffd1dc", "#fff3b0", "#cdeac0", "#cde4ff", "#e8d5ff", "#ffe0c2"];
  z.scena.innerHTML = `<div class="sl-sloik"><i class="sl-wieko"></i><div class="sl-szklo">${lista.map((_, i) =>
      `<i class="sl-k" style="--k:${KOL[i % KOL.length]};left:${8 + (i * 37) % 70}%;bottom:${6 + (i * 13) % 40}%;rotate:${(i * 47) % 70 - 35}deg"></i>`).join("")}</div>
    <span class="sl-etyk">${esc(z.d.zabawa_etykieta || "Dla Tosi 💗")}</span></div>
    <div class="sl-karta ukryte"><p></p><small></small></div>`;
  const sl = z.scena.querySelector(".sl-sloik"), karta = z.scena.querySelector(".sl-karta"), kk = [...z.scena.querySelectorAll(".sl-k")];
  const pokaz = (i, anim) => {
    karta.classList.remove("ukryte"); karta.style.setProperty("--k", KOL[i % KOL.length]);
    karta.querySelector("p").textContent = lista[i]; karta.querySelector("small").textContent = `${i + 1}/${lista.length}`;
    if (anim) karta.animate([{ transform: "translateY(60px) rotate(-8deg) scale(.3)", opacity: 0 }, { transform: "translateY(-6px) rotate(2deg) scale(1.04)", opacity: 1, offset: .7 }, { transform: "none", opacity: 1 }],
      { duration: 650, easing: "cubic-bezier(.2,.8,.3,1)" });
  };
  if (z.gotowe) { kk.forEach(k => k.remove()); pokaz(lista.length - 1); return z.koniec(null, true); }
  z.hint("Stuknij w słoik i wyciągnij karteczkę 🫙");
  let i = 0, blok = false;
  sl.onclick = async () => {
    if (blok || i >= lista.length) return;
    blok = true; navigator.vibrate?.(10);
    const k = kk[kk.length - 1 - i];
    sl.animate([{ transform: "rotate(0)" }, { transform: "rotate(-5deg)" }, { transform: "rotate(4deg)" }, { transform: "rotate(0)" }], { duration: 300 });
    await k.animate([{ transform: "none" }, { transform: "translateY(-190px) rotate(200deg) scale(1.4)", opacity: 0 }], { duration: 500, easing: "ease-in", fill: "forwards" }).finished;
    k.remove(); pokaz(i, true); i++;
    z.hint(i < lista.length ? "Stuknij po kolejną 👆" : "");
    await czekaj(500); blok = false;
    if (i < lista.length || !z.zywa()) return;
    await czekaj(1500); if (!z.zywa()) return;
    z.koniec(KOL);
  };
};

// 🔮 kula śnieżna: potrząśnij (stuknij / przesuń) 3 razy, śnieg opada i odsłania napis
ZABAWY.kula = z => {
  const n = 46;
  z.scena.innerHTML = `<div class="kula"><div class="kula-szklo"><div class="kula-swiat"><span class="kula-dom">🏠</span><span class="kula-ch">🌲</span>
      <span class="kula-ch c2">🌲</span><span class="kula-para">⛄<span>💗</span>⛄</span></div>
      ${Array.from({ length: n }, () => `<i class="kula-p"></i>`).join("")}<div class="kula-napis">${esc(z.d.zabawa_etykieta || "Tosia + Antek")}</div></div>
    <div class="kula-pod"></div></div>`;
  const kula = z.scena.querySelector(".kula"), pl = [...z.scena.querySelectorAll(".kula-p")];
  const lez = () => pl.forEach(p => { p.getAnimations().forEach(a => a.cancel()); p.style.left = (12 + Math.random() * 76) + "%"; p.style.top = (80 + Math.random() * 9) + "%"; });
  if (z.gotowe) { lez(); kula.classList.add("napis"); return z.koniec(null, true); }
  lez();
  z.hint("Potrząśnij kulą: stuknij albo przeciągnij palcem 🔮");
  let wstrz = 0, blok = false, x0 = null;
  const potrzasnij = async () => {
    if (blok || wstrz >= 3) return;
    blok = true; wstrz++; navigator.vibrate?.([15, 30, 15]);
    kula.animate([{ transform: "rotate(0)" }, { transform: "rotate(-9deg) translateX(-8px)" }, { transform: "rotate(8deg) translateX(8px)" }, { transform: "rotate(-5deg)" }, { transform: "rotate(0)" }], { duration: 500 });
    pl.forEach(p => {
      const x = 10 + Math.random() * 80, y = 8 + Math.random() * 50, kx = 12 + Math.random() * 76, ky = wstrz < 3 ? 80 + Math.random() * 9 : 81 + Math.random() * 8;
      p.animate([{ left: p.style.left, top: p.style.top }, { left: x + "%", top: y + "%", offset: .15 },
        { left: (x + kx) / 2 + (Math.random() * 16 - 8) + "%", top: (y + ky) / 2 + "%", offset: .6 }, { left: kx + "%", top: ky + "%" }],
        { duration: 2600 + Math.random() * 1600, easing: "ease-out", fill: "forwards" });
      p.style.left = kx + "%"; p.style.top = ky + "%";
    });
    z.hint(["Pięknie sypie ❄️ Jeszcze!", "Mocniej! ❄️❄️", "A teraz patrz… 👀"][wstrz - 1]);
    await czekaj(700); blok = false;
    if (wstrz < 3) return;
    await czekaj(2300); if (!z.zywa()) return;
    kula.classList.add("napis"); z.hint("");
    await czekaj(1500); if (!z.zywa()) return;
    z.koniec(["#ffffff", "#d9efff", "#ff9ec4", "#8cc4f0", "#e9c47d"]);
  };
  kula.onclick = potrzasnij;
  kula.onpointerdown = e => { x0 = e.clientX; };
  kula.onpointermove = e => { if (x0 !== null && Math.abs(e.clientX - x0) > 40) { x0 = null; potrzasnij(); } };
  kula.onpointerup = kula.onpointercancel = () => { x0 = null; };
};

// 🎡 koło randek: jedno zakręcenie, wynik zapamiętany
ZABAWY.kolo = z => {
  const poz = zabLista(z.d, "🎬 Kino\n⛸️ Łyżwy\n🍕 Pizza\n🎳 Kręgle").slice(0, 8).map(zabEmoji), n = poz.length, kat = 360 / n;
  const KOL = ["#d62839", "#f4f1ea", "#2aa15e", "#e9c47d", "#ff8fb1", "#4f8ff7", "#9b5de5", "#f4a261"];
  const klucz = `kolo_${S.adwent.rok}_${z.nr}`;
  const seg = (i) => { const a = (i * kat - 90) * Math.PI / 180, b = ((i + 1) * kat - 90) * Math.PI / 180;
    return `M100 100 L${100 + 96 * Math.cos(a)} ${100 + 96 * Math.sin(a)} A96 96 0 0 1 ${100 + 96 * Math.cos(b)} ${100 + 96 * Math.sin(b)}Z`; };
  z.scena.innerHTML = `<div class="kolo"><i class="kolo-wsk"></i><svg class="kolo-tar" viewBox="0 0 200 200" aria-hidden="true">
      ${poz.map((p, i) => { const s = (i + .5) * kat; return `<path d="${seg(i)}" fill="${KOL[i % KOL.length]}"/>
        <text transform="rotate(${s} 100 100) translate(100 40)" text-anchor="middle" dominant-baseline="middle">${esc(p.e)}</text>`; }).join("")}
      <circle cx="100" cy="100" r="14" class="kolo-os"/></svg></div>
    <button class="przycisk kolo-btn" type="button">🎡 Zakręć kołem</button><div class="kolo-bon ukryte"></div>`;
  const tar = z.scena.querySelector(".kolo-tar"), btn = z.scena.querySelector(".kolo-btn"), bon = z.scena.querySelector(".kolo-bon");
  const wynik = (i, anim) => {
    btn.classList.add("ukryte"); bon.classList.remove("ukryte");
    bon.innerHTML = `<small>🎟️ Wylosowana randka</small><b>${esc(poz[i].e)} ${esc(poz[i].t)}</b>`;
    if (anim) zabPop(bon, 600);
  };
  const zap = !S.test && !S.podglad ? localStorage.getItem(klucz) : null;
  if (z.gotowe && zap !== null && +zap < n) { tar.style.rotate = `${-(+zap + .5) * kat}deg`; wynik(+zap); return z.koniec(null, true); }
  z.hint("Kręcimy? Los wybierze naszą randkę 🎲");
  btn.onclick = async () => {
    btn.disabled = true; navigator.vibrate?.(10); z.hint("Kręci się… 🌀");
    const i = Math.random() * n | 0, cel = 360 * 6 - (i + .2 + Math.random() * .6) * kat;
    await tar.animate([{ rotate: "0deg" }, { rotate: cel + "deg" }], { duration: 4200, easing: "cubic-bezier(.15,.6,.15,1)", fill: "forwards" }).finished;
    if (!z.zywa()) return;
    if (!S.test && !S.podglad) localStorage.setItem(klucz, i);
    navigator.vibrate?.([30, 50, 30]); z.hint("Los zdecydował! 🎉");
    wynik(i, true);
    await czekaj(900); if (!z.zywa()) return;
    z.koniec(KOL.slice(0, 5));
  };
};

// 🧦 skarpety na kominku: każda skrywa coś z `zabawa_lista` („emoji tekst”)
ZABAWY.skarpety = z => {
  const poz = zabLista(z.d, "🍫 Czekolada\n💌 Liścik\n🎟️ Bon").slice(0, 4).map(zabEmoji);
  const KOL = ["#d62839", "#2aa15e", "#f4f1ea", "#4f8ff7"];
  z.scena.innerHTML = `<div class="kom"><div class="kom-polka">${poz.map((_, i) => `<button type="button" class="skar" data-i="${i}" style="--k:${KOL[i]};--d:${i * .4}s" aria-label="Skarpeta">
      <i class="skar-gora"></i><i class="skar-but"></i></button>`).join("")}</div>
    <div class="kom-otwor"><i class="kom-ogien">🔥</i></div></div><div class="skar-co"></div>`;
  const sk = [...z.scena.querySelectorAll(".skar")], co = z.scena.querySelector(".skar-co");
  const dodaj = (i, anim) => {
    const el = document.createElement("div"); el.className = "skar-rzecz";
    el.innerHTML = `<span>${esc(poz[i].e)}</span><p>${esc(poz[i].t)}</p>`;
    co.appendChild(el); sk[i].classList.add("pusta");
    if (anim) { zabPop(el.querySelector("span"), 600); el.animate([{ opacity: 0 }, { opacity: 1 }], { duration: 500 }); }
  };
  if (z.gotowe) { poz.forEach((_, i) => dodaj(i)); return z.koniec(null, true); }
  z.hint("Mikołaj coś zostawił w skarpetach… stuknij 🧦");
  let ile = 0;
  sk.forEach(s => s.onclick = async () => {
    if (s.classList.contains("pusta")) return;
    navigator.vibrate?.(12);
    await s.animate([{ rotate: "0deg" }, { rotate: "-14deg" }, { rotate: "10deg" }, { rotate: "-5deg" }, { rotate: "0deg" }], { duration: 450 }).finished;
    if (!z.zywa()) return;
    dodaj(+s.dataset.i, true); ile++;
    setTimeout(() => doKarty(co.lastChild), 200);
    z.hint(ile < poz.length ? `Jeszcze ${poz.length - ile} 🧦` : "");
    if (ile < poz.length) return;
    await czekaj(1400); if (!z.zywa()) return;
    z.koniec(["#d62839", "#2aa15e", "#ffffff", "#e9c47d", "#f4a261"]);
  });
};

// ❓ quiz: „pytanie|odp|odp|odp|nr dobrej (1–3) albo *|komentarz”
ZABAWY.quiz = z => {
  const pyt = zabLista(z.d).map(l => { const c = l.split("|").map(x => x.trim()); return { p: c[0], o: c.slice(1, 4).filter(Boolean), ok: c[4] || "*", kom: c[5] || "" }; })
    .filter(x => x.p && x.o.length);
  z.scena.innerHTML = `<div class="quiz"><small class="quiz-nr"></small><p class="quiz-p"></p><div class="quiz-o"></div><p class="quiz-kom"></p></div>`;
  const q = s => z.scena.querySelector(s), box = q(".quiz");
  if (z.gotowe || !pyt.length) { box.innerHTML = `<p class="quiz-p">Quiz zdany na 6 z plusem 🏆</p>`; return z.koniec(null, true); }
  let i = 0, pudla = 0;
  const pokaz = () => {
    const x = pyt[i];
    q(".quiz-nr").textContent = `Pytanie ${i + 1}/${pyt.length}`; q(".quiz-p").textContent = x.p; q(".quiz-kom").textContent = "";
    q(".quiz-o").innerHTML = x.o.map((o, j) => `<button type="button" class="przycisk quiz-b" data-j="${j + 1}">${esc(o)}</button>`).join("");
    box.animate([{ opacity: 0, transform: "translateX(30px)" }, { opacity: 1, transform: "none" }], { duration: 350, easing: "ease-out" });
    let blok = false;
    q(".quiz-o").querySelectorAll("button").forEach(b => b.onclick = async () => {
      if (blok) return;
      const dobra = x.ok === "*" || x.ok.split(",").includes(b.dataset.j);
      if (!dobra) {
        pudla++; navigator.vibrate?.([10, 30, 10]); b.classList.add("zle");
        b.animate([{ transform: "none" }, { transform: "translateX(-7px)" }, { transform: "translateX(7px)" }, { transform: "none" }], { duration: 300 });
        q(".quiz-kom").textContent = ["Hmm… na pewno? 🤨", "Spróbuj jeszcze raz 😉", "Nie, nie, nie 🙈"][pudla % 3];
        return;
      }
      blok = true; b.classList.add("dobrze"); navigator.vibrate?.(15);
      q(".quiz-kom").textContent = x.kom || "Dobrze! ✅";
      zabPop(q(".quiz-kom"), 400);
      await czekaj(2200); if (!z.zywa()) return;
      i++;
      if (i < pyt.length) return pokaz();
      box.innerHTML = `<p class="quiz-p">Koniec quizu! 🏆</p>`;
      z.koniec(["#e9c47d", "#ffffff", "#ff6b9d", "#4f8ff7", "#2aa15e"]);
    });
  };
  z.hint("");
  pokaz();
};

// 🔔 dzwonki: podświetlony dzwonek = następna nuta melodii (Jingle Bells)
ZABAWY.dzwonki = z => {
  const NUTY = [["C", 523.25, "#d62839"], ["D", 587.33, "#f4a261"], ["E", 659.25, "#e9c47d"], ["F", 698.46, "#2aa15e"], ["G", 783.99, "#4f8ff7"]];
  const MEL = [2, 2, 2, 2, 2, 2, 2, 4, 0, 1, 2];
  z.scena.innerHTML = `<div class="dzw-pasek"><i></i></div><div class="dzw">${NUTY.map(([n, , k], i) => `<button type="button" class="dzw-b" data-i="${i}" style="--k:${k};--h:${i * 7}px" aria-label="Dzwonek ${n}">
      <span>🔔</span></button>`).join("")}</div>`;
  const bb = [...z.scena.querySelectorAll(".dzw-b")], pasek = z.scena.querySelector(".dzw-pasek i");
  let ac = null;
  const graj = (i, kiedy = 0) => {
    try {
      ac = ac || new (window.AudioContext || window.webkitAudioContext)();
      const t = ac.currentTime + kiedy, f = NUTY[i][1];
      [[1, .5], [2.76, .12], [5.4, .05]].forEach(([m, g]) => {       // dzwonek = podstawa + dwa „metaliczne” alikwoty
        const o = ac.createOscillator(), v = ac.createGain();
        o.frequency.value = f * m; o.connect(v); v.connect(ac.destination);
        v.gain.setValueAtTime(0, t); v.gain.linearRampToValueAtTime(g * .5, t + .005); v.gain.exponentialRampToValueAtTime(.0001, t + 1.4 / m ** .3);
        o.start(t); o.stop(t + 1.6);
      });
    } catch { }
    const b = bb[i];
    setTimeout(() => b.querySelector("span").animate([{ rotate: "0deg" }, { rotate: "-22deg" }, { rotate: "18deg" }, { rotate: "-8deg" }, { rotate: "0deg" }],
      { duration: 500, easing: "ease-out" }), kiedy * 1000);
  };
  if (z.gotowe) { pasek.style.width = "100%"; return z.koniec(null, true); }
  z.hint("Zagraj melodię: stukaj w świecący dzwonek 🔔 (włącz dźwięk)");
  let k = 0, po = false;
  const nast = () => bb.forEach((b, i) => b.classList.toggle("nast", !po && i === MEL[k]));
  nast();
  bb.forEach((b, i) => b.onclick = async () => {
    graj(i); navigator.vibrate?.(8);
    if (po || i !== MEL[k]) return;
    k++; pasek.style.width = (k / MEL.length * 100) + "%";
    if (k < MEL.length) { nast(); z.hint(k === 3 ? "Jingle bells… 🎶" : k === 7 ? "Jingle all the way! 🎶" : ""); return; }
    po = true; nast(); z.hint("🎶 Brawo! A teraz posłuchaj…");
    await czekaj(700); if (!z.zywa()) return;
    [4, 4, 3, 1, 2, 3, 4].forEach((n, j) => graj(n, j * .28));
    await czekaj(2600); if (!z.zywa()) return;
    z.hint("");
    z.koniec(["#e9c47d", "#d62839", "#2aa15e", "#ffffff", "#4f8ff7"]);
  });
};

// 🤍 opłatek: każde stuknięcie odłamuje kawałek, pod nim życzenie z `zabawa_lista`
ZABAWY.oplatek = z => {
  const zyc = zabLista(z.d, "Wesołych Świąt 💗").slice(0, 6), n = zyc.length;
  const xs = Array.from({ length: n + 1 }, (_, i) => i / n * 100);
  const kraw = i => i === 0 || i === n ? [xs[i], xs[i], xs[i]] : [xs[i] + 4, xs[i] - 3, xs[i] + 2];   // poszarpane łamanie
  z.scena.innerHTML = `<div class="opl">${zyc.map((_, i) => { const a = kraw(i), b = kraw(i + 1);
      return `<i class="opl-k" data-i="${i}" style="clip-path:polygon(${a[0]}% 0,${b[0]}% 0,${b[1]}% 50%,${b[2]}% 100%,${a[2]}% 100%,${a[1]}% 50%)"></i>`; }).join("")}</div>
    <ol class="opl-zyc"></ol>`;
  const opl = z.scena.querySelector(".opl"), kaw = [...opl.children], ol = z.scena.querySelector(".opl-zyc");
  const dodaj = (i, anim) => {
    const li = document.createElement("li"); li.textContent = zyc[i]; ol.appendChild(li);
    if (anim) { li.animate([{ opacity: 0, transform: "translateY(10px)" }, { opacity: 1, transform: "none" }], { duration: 500, easing: "ease-out" }); setTimeout(() => doKarty(li), 150); }
  };
  if (z.gotowe) { opl.classList.add("zjedzony"); zyc.forEach((_, i) => dodaj(i)); return z.koniec(null, true); }
  z.hint("Przełammy się opłatkiem 🤍 Stuknij, żeby odłamać kawałek");
  let i = 0, blok = false;
  opl.onclick = async () => {
    if (blok || i >= n) return;
    blok = true; navigator.vibrate?.([8, 20, 8]);
    const k = kaw[n - 1 - i];
    k.animate([{ transform: "none" }, { transform: `translate(${30 + Math.random() * 30}px,-40px) rotate(${10 + Math.random() * 20}deg)`, opacity: 1, offset: .4 },
      { transform: "translate(80px,-160px) rotate(40deg) scale(.4)", opacity: 0 }], { duration: 800, easing: "ease-in", fill: "forwards" });
    dodaj(i, true); i++;
    z.hint(i < n ? `Kolejny kawałek 🤍 (${i}/${n})` : "");
    await czekaj(650); blok = false;
    if (i < n || !z.zywa()) return;
    await czekaj(1200); if (!z.zywa()) return;
    z.koniec(["#ffffff", "#e9c47d", "#ff8fb1", "#d62839", "#f3d595"]);
  };
};

// ---------------------------------------------------------------- ciasteczka z wróżbą (3 stuknięcia → pęka → karteczka)
function ustawWrozby(d) {
  const w = $("#okno-wroz"), lista = String(d.wrozby || "").split("\n").map(x => x.trim()).filter(Boolean);
  w.classList.toggle("ukryte", !lista.length);
  if (!lista.length) return;
  const c = $("#okno-wroz-ciastko"), kartka = $("#okno-wroz-kartka"), tekst = $("#okno-wroz-tekst"), podp = $("#okno-wroz-podp"), dalej = $("#okno-wroz-dalej");
  let nr = 0, stuk = 0, pekniete = false;
  const nowe = (zWpadem) => {
    stuk = 0; pekniete = false;
    w.classList.remove("pekniete");
    c.getAnimations({ subtree: true }).forEach(a => a.cancel());
    kartka.getAnimations().forEach(a => a.cancel());
    dalej.classList.add("ukryte");
    podp.textContent = `Stuknij w ciasteczko 👆 (${nr + 1}/${lista.length})`;
    c.classList.remove("rysa1", "rysa2");
    if (zWpadem) c.animate([{ transform: "translateY(-220px) rotate(-30deg)", opacity: 0 }, { transform: "translateY(10px) rotate(6deg)", opacity: 1, offset: .7 },
      { transform: "translateY(0) rotate(0)" }], { duration: 650, easing: "cubic-bezier(.3,1.3,.5,1)" });
  };
  c.onclick = async () => {
    if (pekniete) return;
    stuk++;
    navigator.vibrate?.(stuk < 3 ? 15 : [20, 40, 60]);
    if (stuk < 3) {
      c.classList.add("rysa" + stuk);
      c.animate([{ transform: "rotate(0)" }, { transform: `rotate(${-6 * stuk}deg) scale(${1 + .04 * stuk})` }, { transform: `rotate(${5 * stuk}deg)` }, { transform: "rotate(0)" }],
        { duration: 320 + 80 * stuk, easing: "ease-out" });
      podp.textContent = stuk === 1 ? "Mocniej! 💪" : "Jeszcze raz… 👀";
      return;
    }
    pekniete = true;
    w.classList.add("pekniete");
    const opt = { duration: 700, easing: "cubic-bezier(.2,.8,.3,1)", fill: "forwards" };
    c.querySelector(".l").animate([{ transform: "translate(0,0) rotate(0)" }, { transform: "translate(-95px, 40px) rotate(-35deg)", opacity: .9 }], opt);
    c.querySelector(".p").animate([{ transform: "translate(0,0) rotate(0)" }, { transform: "translate(95px, 40px) rotate(35deg)", opacity: .9 }], opt);
    tekst.textContent = lista[nr];
    kartka.animate([{ transform: "translate(-50%, -50%) scale(.1, .1)", opacity: 0 }, { transform: "translate(-50%, -50%) scale(.3, 1)", opacity: 1, offset: .35 },
      { transform: "translate(-50%, -50%) scale(1.06, 1)", offset: .8 }, { transform: "translate(-50%, -50%) scale(1, 1)", opacity: 1 }],
      { duration: 900, delay: 150, easing: "cubic-bezier(.2,.8,.3,1)", fill: "forwards" });
    nr++;
    podp.textContent = nr < lista.length ? "" : "To była ostatnia wróżba 🥠✨";
    if (nr < lista.length) { await czekaj(1100); dalej.classList.remove("ukryte"); }
    else konfetti(["#e9c47d", "#c8102e", "#ffffff", "#f3d595", "#ff6b9d"]);
  };
  dalej.onclick = () => nowe(true);
  nowe(false);
}

// ---------------------------------------------------------------- miłosometr (skala się psuje i wychodzi 67/10)
function ustawMilosometr(d) {
  const m = $("#okno-milo");
  m.classList.toggle("ukryte", !d.milosometr);
  if (!d.milosometr) return;
  const wynik = +d.milosometr || 67, liczba = $("#okno-milo-liczba"), pas = $("#okno-milo-pas"), opis = $("#okno-milo-opis"), b = $("#okno-milo-btn");
  const reset = () => { m.className = "milosometr"; liczba.textContent = "?"; pas.style.width = "0%"; opis.textContent = "Ciekawe, ile wyjdzie… 🤔"; b.disabled = false; b.textContent = "📏 Zmierz, ile Cię kocham"; };
  reset();
  b.onclick = async () => {
    reset(); b.disabled = true; b.textContent = "Mierzę… 📡";
    m.classList.add("mierzy");
    for (let v = 0; v <= 10; v++) {                         // spokojnie do 10/10…
      liczba.textContent = v; pas.style.width = v * 10 + "%";
      if (v === 10) opis.textContent = "10/10… chwila, to jeszcze nie koniec 😳";
      navigator.vibrate?.(5);
      await czekaj(v < 8 ? 110 : 260);
    }
    m.classList.add("przeciazenie"); opis.textContent = "⚠️ Uwaga: skala przekroczona!";
    navigator.vibrate?.([30, 30, 30, 30, 60]);
    const przystanek = wynik > 67 ? 67 : wynik;            // przy 69: chwila na 67 (six seven), potem dociąga
    for (let v = 11; v <= przystanek; v += Math.max(1, Math.round((przystanek - v) / 6))) { liczba.textContent = v; await czekaj(45); }
    liczba.textContent = przystanek;
    if (wynik > 67) {
      m.classList.remove("przeciazenie"); opis.textContent = "67… 🤲 six seven… a nie, czekaj…";
      await czekaj(1400);
      for (let v = 68; v <= wynik; v++) { m.classList.add("przeciazenie"); liczba.textContent = v; navigator.vibrate?.(40); await czekaj(600); }
    }
    liczba.textContent = wynik;
    m.classList.remove("mierzy"); m.classList.add("wynik");
    opis.textContent = { 67: "67/10 🤲 SIX SEVEN! (miłosometr nie wytrzymał 💥)", 69: "69/10 😏 (miłosometr nie wytrzymał 💥)" }[wynik] || `${wynik}/10 (miłosometr nie wytrzymał 💥)`;
    konfetti(["#e9c47d", "#ff6b9d", "#ffffff", "#7c5cff", "#ffd166"]);
    b.disabled = false; b.textContent = "🔁 Zmierz jeszcze raz";
  };
}

// ---------------------------------------------------------------- zdrapka (zdrapuje się palcem złotą warstwę)
let zdrapkaNr = null;
function ustawZdrapke(d, nr) {
  const z = $("#okno-zdr"), c = $("#okno-zdr-plotno");
  z.classList.toggle("ukryte", !d.zdrapka);
  z.classList.remove("odkryta");
  zdrapkaNr = nr;
  if (!d.zdrapka) return;
  $("#okno-zdr-tytul").textContent = d.zdrapka_tytul || "Zdrapka";
  $("#okno-zdr-tresc").textContent = d.zdrapka;
  const klucz = `zdrapka_${S.adwent.rok}_${nr}`;
  if (!S.test && !S.podglad && localStorage.getItem(klucz)) { z.classList.add("odkryta"); c.style.display = "none"; return; }
  c.style.display = ""; c.style.opacity = "";
  requestAnimationFrame(() => requestAnimationFrame(() => {
    if (zdrapkaNr !== nr) return;
    const r = c.getBoundingClientRect(), dpr = Math.min(devicePixelRatio || 1, 2), W = r.width, H = r.height;
    c.width = W * dpr; c.height = H * dpr;
    const x = c.getContext("2d", { willReadFrequently: true });
    x.setTransform(dpr, 0, 0, dpr, 0, 0);
    x.globalCompositeOperation = "source-over";
    const g = x.createLinearGradient(0, 0, W, H);
    g.addColorStop(0, "#f7e2a6"); g.addColorStop(.35, "#d9a94f"); g.addColorStop(.5, "#fff1c4"); g.addColorStop(.65, "#c9954a"); g.addColorStop(1, "#e9c47d");
    x.fillStyle = g; x.fillRect(0, 0, W, H);
    for (let i = 0; i < 260; i++) {                       // drobny brokat
      x.fillStyle = `rgba(255,255,255,${Math.random() * .35})`;
      x.fillRect(Math.random() * W, Math.random() * H, 1.5, 1.5);
    }
    x.fillStyle = "rgba(90,50,10,.12)";
    for (let i = -H; i < W; i += 14) { x.beginPath(); x.moveTo(i, H); x.lineTo(i + H, 0); x.lineTo(i + H + 5, 0); x.lineTo(i + 5, H); x.fill(); }
    x.fillStyle = "#6b3f0c"; x.textAlign = "center"; x.textBaseline = "middle";
    x.font = "700 20px Georgia, serif"; x.fillText("✨ Zdrap mnie palcem ✨", W / 2, H / 2 - 10);
    x.font = "500 13px system-ui, sans-serif"; x.fillStyle = "rgba(107,63,12,.75)"; x.fillText("🎅 prezent od Mikołaja w środku", W / 2, H / 2 + 16);
    x.globalCompositeOperation = "destination-out";
    x.lineCap = x.lineJoin = "round"; x.lineWidth = 38;
    let ost = null, ruchy = 0, gotowe = false;
    const pkt = e => { const b = c.getBoundingClientRect(); return [e.clientX - b.left, e.clientY - b.top]; };
    const ile = () => {                                   // jaka część złota zdrapana (próbka co 8 px)
      const dane = x.getImageData(0, 0, c.width, c.height).data;
      let puste = 0, wsz = 0;
      for (let i = 3; i < dane.length; i += 4 * 8) { wsz++; if (dane[i] < 40) puste++; }
      return puste / wsz;
    };
    const odkryj = () => {
      if (gotowe) return; gotowe = true;
      c.animate([{ opacity: 1 }, { opacity: 0 }], { duration: 600, fill: "forwards" }).finished.then(() => { c.style.display = "none"; });
      z.classList.add("odkryta");
      navigator.vibrate?.([30, 40, 60]);
      konfetti(["#e9c47d", "#ffffff", "#c8102e", "#f3d595", "#ff6b6b"]);
      if (!S.test && !S.podglad) localStorage.setItem(klucz, "1");
    };
    c.onpointerdown = e => { c.setPointerCapture(e.pointerId); ost = pkt(e); x.beginPath(); x.arc(ost[0], ost[1], 19, 0, 7); x.fill(); };
    c.onpointermove = e => {
      if (!ost || gotowe) return;
      const p = pkt(e);
      x.beginPath(); x.moveTo(ost[0], ost[1]); x.lineTo(p[0], p[1]); x.stroke();
      ost = p;
      if (++ruchy % 6 === 0) { navigator.vibrate?.(4); if (ile() > .5) odkryj(); }
    };
    c.onpointerup = c.onpointercancel = () => { ost = null; if (!gotowe && ile() > .5) odkryj(); };
  }));
}

// ---------------------------------------------------------------- śnieg (płatki w okienku)
function sniezynka(r) {
  const ramie = a => `<g transform="rotate(${a} 50 50)"><path d="M50 50 V${50 - r} M50 ${50 - r * .55} l-${r * .2} -${r * .2} M50 ${50 - r * .55} l${r * .2} -${r * .2} M50 ${50 - r * .8} l-${r * .13} -${r * .13} M50 ${50 - r * .8} l${r * .13} -${r * .13}"/></g>`;
  return `<g fill="none" stroke="rgba(225,240,255,.5)" stroke-width="3" stroke-linecap="round">${[0, 60, 120, 180, 240, 300].map(ramie).join("")}</g>`;
}
function sniegWOknie(karta, bezSniezynek = false) {
  const platki = Array.from({ length: 26 }, () => {
    const w = 6 + Math.random() * 10, t = 7 + Math.random() * 9;
    return `<span style="left:${Math.random() * 100}%;width:${w}px;height:${w}px;animation-duration:${t}s,${3 + Math.random() * 3}s;animation-delay:-${Math.random() * t}s,-${Math.random() * 3}s;opacity:${.45 + Math.random() * .5}"></span>`;
  }).join("");
  karta.insertAdjacentHTML("afterbegin",
    `<div class="ozdoba snieg-pada" aria-hidden="true">${platki}</div>` + (bezSniezynek ? "" : `
     <svg class="ozdoba lewa sniezka" viewBox="0 0 100 100" aria-hidden="true">${sniezynka(40)}</svg>
     <svg class="ozdoba prawa sniezka" viewBox="0 0 100 100" aria-hidden="true">${sniezynka(30)}</svg>`));
}

// ---------------------------------------------------------------- piwonie (SVG)
function piwonia(cx, cy, r, jasna = "#fbdbe4", srednia = "#f4b6c8", ciemna = "#e58aa6") {
  const platki = (n, odl, rx, ry, kol, obrot = 0) => Array.from({ length: n }, (_, i) => {
    const a = obrot + i * 360 / n;
    return `<ellipse cx="${cx}" cy="${cy - odl}" rx="${rx}" ry="${ry}" fill="${kol}" stroke="rgba(190,90,120,.25)" stroke-width=".6" transform="rotate(${a} ${cx} ${cy})"/>`;
  }).join("");
  return platki(9, r * .52, r * .42, r * .5, jasna) + platki(8, r * .34, r * .34, r * .4, srednia, 20)
    + platki(6, r * .18, r * .24, r * .28, jasna, 10) + `<circle cx="${cx}" cy="${cy}" r="${r * .17}" fill="${ciemna}"/>`
    + platki(5, r * .07, r * .12, r * .14, srednia, 30);
}
const BUKIET = `<svg viewBox="0 0 100 124" aria-hidden="true">
  <path d="M50 120 L40 70 M50 120 L50 66 M50 120 L60 70" stroke="#5c8a4f" stroke-width="3" fill="none"/>
  <ellipse cx="24" cy="62" rx="15" ry="6" fill="#6f9e5f" transform="rotate(-35 24 62)"/><ellipse cx="78" cy="60" rx="15" ry="6" fill="#6f9e5f" transform="rotate(35 78 60)"/>
  <ellipse cx="50" cy="28" rx="14" ry="5" fill="#7fae6d" transform="rotate(-80 50 28)"/>
  ${piwonia(30, 50, 20)}${piwonia(70, 48, 20, "#fde6ec", "#f7c2d1", "#ec98b2")}${piwonia(50, 32, 22, "#fce0e8", "#f5bccc", "#e68fab")}
  <path d="M26 72 L50 122 L74 72 Z" fill="#fff6f1" stroke="#efc9d3" stroke-width="1.5"/>
  <path d="M30 76 L50 118 L50 76 Z" fill="rgba(240,200,212,.35)"/>
  <path d="M44 92 q-12 -6 -14 4 q10 4 14 -4 q12 -6 14 4 q-10 4 -14 -4" fill="#f08fab"/><circle cx="44" cy="92" r="2.6" fill="#e27397"/>
</svg>`;

// dzień 3: prezent ożywa (oczka, rączki, nóżki), rozgląda się, podchodzi, wyjmuje bukiet piwonii; stuknięcie w kwiaty → zasłaniają ekran
async function graLudzik(o, otworz, mowi = "") {
  const pr = o.querySelector(".prezent"), ruchEl = o.querySelector(".prezent-ruch"), napis = o.querySelector(".otw-napis span");
  const wieko = o.querySelector(".prezent-wieko");
  o.classList.add("gra-ludzik");
  o.querySelector(".prezent-pudlo").insertAdjacentHTML("beforebegin", `<div class="bukiet">${BUKIET}</div>`);
  pr.insertAdjacentHTML("beforeend", `<div class="ludzik-czesci">
    <div class="oczy"><i class="oko"><b></b></i><i class="oko"><b></b></i></div>
    <div class="reka lewa"><i></i></div><div class="reka prawa"><i></i></div>
    <div class="noga lewa"></div><div class="noga prawa"></div></div>`);
  const bukiet = o.querySelector(".bukiet"), oczy = o.querySelector(".oczy"), zrenice = [...o.querySelectorAll(".oko b")];
  const [rL, rP] = o.querySelectorAll(".reka"), nogi = [...o.querySelectorAll(".noga")];
  const koniec = () => o.classList.contains("start") || !o.isConnected;
  const A = (el, kl, ms, ease = "cubic-bezier(.3,1.25,.5,1)") => el.animate(kl, { duration: ms, easing: ease, fill: "forwards" }).finished;
  const reka = (el, a, b, ms, sy = 1) => A(el, [{ transform: `rotate(${a}deg) scaleY(${sy})` }, { transform: `rotate(${b}deg) scaleY(1)` }], ms, "ease-in-out");
  const buk = (x, y, s, r = 0) => ({ transform: `translate(${x - 40}px, ${y - 48}px) scale(${s}) rotate(${r}deg)` });
  bukiet.style.transform = buk(85, 112, .55).transform;
  pr.style.animation = "none";
  napis.textContent = "…";
  await czekaj(900); if (koniec()) return;
  // wysuwa oczka, rączki i nóżki
  navigator.vibrate?.(10);
  A(oczy, [{ transform: "scale(0)" }, { transform: "scale(1)" }], 450);
  nogi.forEach(n => A(n, [{ transform: "scaleY(0)" }, { transform: "scaleY(1)" }], 400));
  reka(rL, 25, 25, 420, 0); await reka(rP, -25, -25, 420, 0);
  napis.textContent = "👀";
  // rozgląda się
  for (const [x, y] of [[-5, 0], [5, 0], [-4, -3], [0, 0]]) { zrenice.forEach(z => z.style.setProperty("--p", `translate(${x}px, ${y}px)`)); await czekaj(420); if (koniec()) return; }
  // kręci się (podskok w lewo i w prawo, potem obrót)
  await A(pr, [{ transform: "none" }, { transform: "translateY(-16px) rotate(-10deg)" }, { transform: "none" },
    { transform: "translateY(-16px) rotate(10deg)" }, { transform: "none" }], 1100, "ease-in-out");
  await A(pr, [{ transform: "scaleX(1)" }, { transform: "scaleX(.08)" }, { transform: "scaleX(1)" }, { transform: "scaleX(.08)" }, { transform: "scaleX(1)" }], 900, "ease-in-out");
  if (koniec()) return;
  // podchodzi bliżej ekranu (krok za krokiem)
  const kroki = nogi.map((n, i) => n.animate([{ transform: "rotate(0)" }, { transform: `rotate(${i ? 22 : -22}deg)` }, { transform: "rotate(0)" }, { transform: `rotate(${i ? -22 : 22}deg)` }, { transform: "rotate(0)" }],
    { duration: 520, iterations: 3 }));
  pr.animate([{ transform: "translateY(0)" }, { transform: "translateY(-6px)" }, { transform: "translateY(0)" }], { duration: 260, iterations: 6 });
  await A(ruchEl, [{ transform: "translateY(0) scale(1)" }, { transform: "translateY(-26px) scale(1.3)" }], 1560, "ease-out");
  kroki.forEach(k => k.cancel());
  if (koniec()) return;
  napis.textContent = "Ma coś dla Ciebie… 💝";
  // jedna ręka podnosi pokrywkę, druga sięga do środka
  reka(rP, -25, -170, 650);
  await czekaj(320);
  A(wieko, [{ transform: "none" }, { transform: "translate(16px, -44px) rotate(14deg)" }], 600, "ease-out");
  await reka(rL, 25, 215, 700);
  await czekaj(200); if (koniec()) return;
  // wyjmuje bukiet piwonii
  await A(bukiet, [buk(85, 112, .55), buk(62, 8, .85)], 700, "ease-out");
  reka(rL, 215, 150, 650);
  await A(bukiet, [buk(62, 8, .85), buk(-18, 22, 1, -12)], 650, "ease-in-out");
  // zamyka pokrywkę
  A(wieko, [{ transform: "translate(16px, -44px) rotate(14deg)" }, { transform: "none" }], 450, "cubic-bezier(.5,0,.6,1.4)");
  await reka(rP, -170, -25, 500);
  navigator.vibrate?.(15);
  if (koniec()) return;
  // prezent „mówi” (dymek nad nim, litera po literze)
  let dymek = null;
  if (mowi) {
    dymek = document.createElement("div");
    dymek.className = "dymek-mowy";
    o.querySelector(".otw-srodek").prepend(dymek);
    for (const znak of [...mowi]) { if (koniec()) break; dymek.textContent += znak; await czekaj(/[ ,.:!?]/.test(znak) ? 90 : 45); }
    await czekaj(500);
  }
  if (koniec()) return;
  napis.textContent = "Stuknij w kwiaty 💐";
  bukiet.classList.add("klikalny");
  await new Promise(r => bukiet.addEventListener("pointerdown", e => { e.stopPropagation(); r(); }, { once: true }));
  if (koniec()) return;
  dymek?.animate([{ opacity: 1 }, { opacity: 0, transform: "translate(-50%, -10px)" }], { duration: 300, fill: "forwards" }).finished.then(() => dymek.remove());
  // kwiaty lecą do ekranu i zasłaniają ludzika
  const rc = bukiet.getBoundingClientRect(), W = innerWidth, H = innerHeight;
  const lot = document.createElement("div");
  lot.className = "bukiet-lot"; lot.innerHTML = BUKIET;
  Object.assign(lot.style, { left: rc.left + "px", top: rc.top + "px", width: rc.width + "px", height: rc.height + "px" });
  o.appendChild(lot); bukiet.remove();
  napis.textContent = "";
  const skala = Math.max(W / rc.width, H / rc.height) * 2.6;
  const dx = W / 2 - (rc.left + rc.width / 2), dy = H / 2 - (rc.top + rc.height * .4);
  await lot.animate([{ transform: "translate(0,0) scale(1)" }, { transform: `translate(${dx}px, ${dy}px) scale(${skala})` }],
    { duration: 1000, easing: "cubic-bezier(.5,0,.3,1)", fill: "forwards" }).finished;
  // za kwiatami: ludzik znowu zwykłym prezentem
  o.querySelector(".ludzik-czesci")?.remove();
  [ruchEl, pr, wieko].forEach(e => e.getAnimations().forEach(a => a.cancel()));
  pr.style.animation = "";
  o.classList.remove("gra-ludzik");
  await czekaj(250);
  await lot.animate([{ opacity: 1 }, { opacity: 0 }], { duration: 650, easing: "ease-out", fill: "forwards" }).finished;
  lot.remove();
  if (koniec()) return;
  napis.textContent = "Stuknij w prezent, żeby go otworzyć";
  setTimeout(() => o.addEventListener("click", otworz), 50);
}

// dzień 2: mały prezent ucieka 8 razy, potem wraca duży na środek i trzeba zbić mu HP (15 stuknięć)
function graUcieka(o, otworz) {
  const UCIECZKI = 8, HP = 15;
  const ruchEl = o.querySelector(".prezent-ruch"), prezent = o.querySelector(".prezent");
  const pasek = o.querySelector(".hp i"), tekst = o.querySelector(".otw-napis span");
  const docinki = ["Ucieka! 😄", "Prawie!", "Hehe, nie tak łatwo", "Jeszcze raz!", "Szybciej! 🏃‍♀️", "Uuu, blisko", "No dalej!", "Już prawie…"];
  let ucieczki = 0, hp = HP, x = 0, y = 0;
  const wybuch = (ev, znak) => {               // emoji w miejscu stuknięcia
    const s = document.createElement("span");
    s.className = "trafienie"; s.textContent = znak;
    s.style.left = ev.clientX + "px"; s.style.top = ev.clientY + "px";
    o.appendChild(s); setTimeout(() => s.remove(), 700);
  };
  prezent.addEventListener("pointerdown", ev => {
    ev.preventDefault();
    if (o.classList.contains("start")) return;
    if (ucieczki < UCIECZKI) {
      ucieczki++;
      navigator.vibrate?.(8);
      if (ucieczki === UCIECZKI) {             // wraca na środek, większy, z paskiem HP
        x = y = 0;
        o.classList.add("boss");
        tekst.textContent = "Teraz go rozbij! Stukaj szybko 💥";
        ruchEl.style.transform = "translate(0, 0) scale(1.2)";
        return;
      }
      tekst.textContent = docinki[(ucieczki - 1) % docinki.length];
      const r = o.getBoundingClientRect(), mx = r.width / 2 - 70, my = r.height / 2 - 120;
      let nx, ny, proby = 0;
      do { nx = (Math.random() * 2 - 1) * mx; ny = (Math.random() * 2 - 1) * my - 40; }
      while (Math.hypot(nx - x, ny - y) < Math.min(mx, my) * .8 && ++proby < 20);
      x = nx; y = ny;
      ruchEl.style.transform = `translate(${x}px, ${y}px) scale(.6) rotate(${Math.random() * 30 - 15}deg)`;
      return;
    }
    hp--;
    pasek.style.width = Math.max(0, hp / HP * 100) + "%";
    navigator.vibrate?.(12);
    wybuch(ev, ["💥", "✨", "💗", "⭐"][hp % 4]);
    prezent.animate([{ transform: "scale(1)" }, { transform: `scale(.88) rotate(${hp % 2 ? 7 : -7}deg)` }, { transform: "scale(1)" }],
      { duration: 160, easing: "ease-out" });
    if (hp <= 0) { o.classList.add("pokonany"); setTimeout(otworz, 250); }
  });
}
const czekaj = ms => new Promise(r => setTimeout(r, ms));

async function otworz(nr, nakl = null) {
  const k = S.adwent.kafelki.find(x => x.nr === nr);
  if (k.status === "wkrotce" && !S.admin) return zamkniety(k);
  if (nakl && k.otwarte) { nakl.remove(); document.body.style.overflow = ""; nakl = null; }
  let schowaj = null, animacja = null;
  if (!k.otwarte && (ruch() || nakl)) {
    if (k.intro === "67" && ruch()) { nakl?.remove(); nakl = null; await intro67(k.data); }
    schowaj = await rozpakuj(nr, k.gra, nakl, k.mowi);               // liczy się jako otwarcie dopiero po stuknięciu w prezent
    animacja = czekaj(1500);
  }
  const r = await fetch(`/api/dzien/${nr}${symulacja}`, { cache: "no-store" });
  if (!r.ok) { schowaj?.(); document.body.style.overflow = ""; return; }
  const d = await r.json();
  if (animacja) {                                // w trakcie animacji zdjęcia już się ładują
    String(d.plik || "").split("|").filter(f => /\.(jpe?g|png|webp|gif)$/i.test(f)).forEach(f => { new Image().src = "/pliki/" + encodeURIComponent(f); });
    await animacja;
  }
  $("#okno-data").textContent = `Okienko ${nr} · ${dataPl(k.data)}`;
  $("#okno-emoji").textContent = d.emoji || "🎁";
  $("#okno-tytul").textContent = d.tytul || "";
  $("#okno-tekst").textContent = d.tekst || "";
  ustawGlosowke(d);
  ustawMuzyke(d);
  ustawZdrapke(d, nr);
  ustawMilosometr(d);
  ustawWrozby(d);
  ustawList(d, nr);
  ustawZabawe(d, nr);
  const ciek = $("#okno-ciek");                    // składana ciekawostka pod tekstem (opcjonalna)
  ciek.classList.toggle("ukryte", !d.ciekawostka);
  ciek.open = false;
  $("#okno-ciek-tytul").textContent = d.ciekawostka_tytul || "Ciekawostka";
  $("#okno-ciek-tekst").textContent = d.ciekawostka || "";
  const plik = $("#okno-plik");
  plik.innerHTML = "";
  if (d.media_pod) $("#okno-muz").after(plik); else $("#okno-tytul").after(plik);   // zdjęcia/filmy nad albo pod tekstem
  plik.classList.toggle("pod-tekstem", !!d.media_pod);
  const media = String(d.plik || "").split("|").map(x => x.trim()).filter(Boolean);   // kilka plików: "a.jpg|b.jpg"
  const el = f => {
    const u = "/pliki/" + encodeURIComponent(f);
    if (/\.(mp4|mov)$/i.test(f)) return `<video src="${u}#t=0.1" controls playsinline preload="metadata"></video>`;   // #t=0.1: iPhone pokazuje 1. klatkę
    if (/\.(mp3|m4a)$/i.test(f)) return `<audio src="${u}" controls></audio>`;
    return `<img src="${u}" alt="" loading="lazy">`;
  };
  if (media.length === 1) plik.innerHTML = el(media[0]);
  else if (media.length > 1) {
    plik.innerHTML = `<div class="galeria-ramka">
        <div class="galeria">${media.map(f => `<div class="galeria-el">${el(f)}</div>`).join("")}</div>
        <span class="galeria-licz">1 / ${media.length}</span>
      </div>
      <div class="galeria-kropki">${media.map((_, i) => `<i class="${i ? "" : "akt"}"></i>`).join("")}</div>`;
    const g = plik.querySelector(".galeria"), kr = [...plik.querySelectorAll(".galeria-kropki i")];
    const licz = plik.querySelector(".galeria-licz");
    const n = media.length, nr = () => g.clientWidth ? Math.round(g.scrollLeft / g.clientWidth) : 0;
    const idz = j => g.scrollTo({ left: Math.max(0, Math.min(n - 1, j)) * g.clientWidth, behavior: "smooth" });
    const odswiez = () => {
      const i = nr();
      kr.forEach((x, j) => x.classList.toggle("akt", i === j));
      licz.textContent = `${i + 1} / ${n}`;
      [...g.children].forEach((c, j) => j !== i && c.querySelector("video")?.pause());   // film z innego slajdu nie gra w tle
    };
    odswiez();
    g.addEventListener("scroll", odswiez, { passive: true });
    kr.forEach((x, j) => x.onclick = () => idz(j));
    // podpowiedź: galeria lekko „zagląda” do następnego zdjęcia, aż ona sama przewinie
    let dotknieta = false;
    const stop = () => { dotknieta = true; clearInterval(zajawkaT); };
    ["touchstart", "pointerdown", "wheel"].forEach(e => g.addEventListener(e, stop, { passive: true, once: true }));
    kr.forEach(b => b.addEventListener("click", stop));
    const zajawka = () => {
      if (dotknieta || !ruch() || $("#okno").classList.contains("ukryte")) return;
      const kier = nr() === n - 1 ? 1 : -1;
      [...g.children].forEach(c => c.animate(
        [{ transform: "translateX(0)" }, { transform: `translateX(${kier * 18}%)`, offset: .45 }, { transform: "translateX(0)" }],
        { duration: 1100, easing: "cubic-bezier(.45,0,.25,1)" }));
    };
    clearInterval(zajawkaT);
    setTimeout(zajawka, 1800);
    zajawkaT = setInterval(zajawka, 10000);
  }
  const l = $("#okno-link");
  l.classList.toggle("ukryte", !d.link);
  if (d.link) { l.href = d.link; l.textContent = d.link_tekst || "Otwórz"; }
  const okno = $("#okno");
  [...okno.classList].filter(c => c.startsWith("motyw-")).forEach(c => okno.classList.remove(c));
  okno.querySelectorAll(".ozdoba").forEach(e => e.remove());
  if (d.motyw) {
    okno.classList.add("motyw-" + d.motyw);
    if (d.motyw === "piwonie") $(".okno-karta").insertAdjacentHTML("afterbegin",
      `<svg class="ozdoba lewa" viewBox="0 0 100 100" aria-hidden="true">${piwonia(38, 40, 30)}${piwonia(78, 16, 16, "#fde6ec", "#f7c2d1", "#ec98b2")}</svg>
       <svg class="ozdoba prawa" viewBox="0 0 100 100" aria-hidden="true">${piwonia(62, 40, 30, "#fde6ec", "#f7c2d1", "#ec98b2")}${piwonia(22, 18, 15)}</svg>`);
    if (d.motyw === "snieg") sniegWOknie($(".okno-karta"));
    if (d.motyw === "mikolajki") sniegWOknie($(".okno-karta"), true);
  }
  okno.classList.remove("ukryte");
  $(".okno-karta").scrollTop = 0;
  document.body.style.overflow = "hidden";
  schowaj?.();
  if (!k.otwarte) { konfetti({ piwonie: ["#fbdbe4", "#f4b6c8", "#fde6ec", "#ffffff", "#e58aa6"], snieg: ["#ffffff", "#dbeeff", "#a9d2f5", "#ffffff", "#6fa8dc"], mikolajki: ["#c8102e", "#ffffff", "#e9c47d", "#ff6b6b", "#ffffff"] }[d.motyw]); if (!S.test) { k.otwarte = true; S.adwent.otwartych++; } }
  S.adwent.nieotwarte = d.nieotwarte;
  plakietka(d.nieotwarte);
}

function zamknij() {
  $("#okno-glos-audio").pause();
  $("#okno-muz-audio").pause();
  clearInterval(zajawkaT);
  $("#okno").classList.add("ukryte");
  document.body.style.overflow = "";
  $("#okno-plik").querySelectorAll("video,audio").forEach(m => m.pause());
  rysujStart();
  rysujAdwent();
}
$("#okno").addEventListener("click", e => { if (e.target.hasAttribute("data-zamknij")) zamknij(); });
document.addEventListener("keydown", e => { if (e.key === "Escape" && !$("#okno").classList.contains("ukryte")) zamknij(); });

// ---------------------------------------------------------------- nawigacja
function pokaz() {
  const adwent = location.hash === "#adwent";
  $("#widok-start").classList.toggle("ukryte", adwent);
  $("#widok-adwent").classList.toggle("ukryte", !adwent);
  window.scrollTo(0, 0);
}
$("#karta-adwent").onclick = () => { location.hash = "adwent"; };
$("#wstecz").onclick = () => { if (history.length > 1 && document.referrer !== "") history.back(); else location.hash = ""; };
window.addEventListener("hashchange", pokaz);

// ---------------------------------------------------------------- śnieg i konfetti
function snieg() {
  if (matchMedia("(prefers-reduced-motion: reduce)").matches) return;
  const c = $("#snieg"), x = c.getContext("2d");
  let W, H, p;
  const rozmiar = () => {
    const dpr = Math.min(devicePixelRatio || 1, 2);
    W = innerWidth; H = innerHeight; c.width = W * dpr; c.height = H * dpr; x.setTransform(dpr, 0, 0, dpr, 0, 0);
    p = Array.from({ length: Math.round(Math.min(70, W / 12)) }, () => ({
      x: Math.random() * W, y: Math.random() * H, r: Math.random() * 1.8 + .6, v: Math.random() * .4 + .2, f: Math.random() * 6.28 }));
  };
  rozmiar(); addEventListener("resize", rozmiar);
  const klatka = () => {
    x.clearRect(0, 0, W, H);
    x.fillStyle = "rgba(255,250,240,.8)";
    for (const s of p) {
      s.y += s.v; s.f += .01; s.x += Math.sin(s.f) * .3;
      if (s.y > H + 4) { s.y = -4; s.x = Math.random() * W; }
      x.beginPath(); x.arc(s.x, s.y, s.r, 0, 6.28); x.fill();
    }
    if (!document.hidden) requestAnimationFrame(klatka); else document.addEventListener("visibilitychange", () => requestAnimationFrame(klatka), { once: true });
  };
  klatka();
}

function konfetti(wlasne) {
  if (matchMedia("(prefers-reduced-motion: reduce)").matches) return;
  const c = $("#konfetti"), x = c.getContext("2d");
  const dpr = Math.min(devicePixelRatio || 1, 2), W = innerWidth, H = innerHeight;
  c.width = W * dpr; c.height = H * dpr; x.setTransform(dpr, 0, 0, dpr, 0, 0);
  const kolory = wlasne || ["#e9c47d", "#f7efe4", "#c43c62", "#f3d595", "#8fb7a5"];
  const p = Array.from({ length: 120 }, () => ({
    x: W / 2, y: H * .45, vx: (Math.random() - .5) * 14, vy: -Math.random() * 14 - 4,
    r: Math.random() * 6.28, vr: (Math.random() - .5) * .3, w: Math.random() * 6 + 4, k: kolory[Math.random() * 5 | 0] }));
  const t0 = performance.now();
  const klatka = t => {
    x.clearRect(0, 0, W, H);
    for (const q of p) {
      q.vy += .35; q.vx *= .99; q.x += q.vx; q.y += q.vy; q.r += q.vr;
      x.save(); x.translate(q.x, q.y); x.rotate(q.r); x.fillStyle = q.k; x.fillRect(-q.w / 2, -q.w / 4, q.w, q.w / 2); x.restore();
    }
    if (t - t0 < 2600) requestAnimationFrame(klatka); else x.clearRect(0, 0, W, H);
  };
  requestAnimationFrame(klatka);
}

// ---------------------------------------------------------------- start
if ("serviceWorker" in navigator) navigator.serviceWorker.register("/sw.js");
// nic na jej stronie nie da się zaznaczyć ani przytrzymać do menu
// bez powiększania (szczypanie, podwójne stuknięcie przy szybkim klikaniu)
["gesturestart", "gesturechange", "gestureend"].forEach(e => document.addEventListener(e, ev => ev.preventDefault(), { passive: false }));
document.addEventListener("touchmove", ev => { if (ev.touches.length > 1) ev.preventDefault(); }, { passive: false });
document.addEventListener("dblclick", ev => ev.preventDefault(), { passive: false });
["selectstart", "contextmenu", "dragstart"].forEach(e => document.addEventListener(e, ev => ev.preventDefault()));
document.addEventListener("selectionchange", () => { const s = getSelection(); if (s && s.rangeCount && !s.isCollapsed) s.removeAllRanges(); });
document.addEventListener("visibilitychange", () => { if (!document.hidden) wczytaj(); });
setInterval(() => { if (!document.hidden) wczytaj(); }, 5 * 60 * 1000);   // o północy nowe okienko pojawi się samo
pokaz();
snieg();
wczytaj();
