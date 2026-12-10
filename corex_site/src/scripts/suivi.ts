import { DEMO, ETAPES, LABELS, type SuiviPublic } from '../data/suivi';

/**
 * Point d'accès aux données de suivi.
 * Aujourd'hui : jeu de démonstration. Plus tard : lecture du document
 * `suivi_public/{numero}` dans Firestore (collection miroir sans données
 * personnelles) — seule cette fonction aura à changer.
 */
async function chercherColis(numero: string): Promise<SuiviPublic | null> {
  return DEMO[numero] ?? null;
}

const esc = (s: string) =>
  s.replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' })[c]!);

function rendre(c: SuiviPublic, whatsapp: string): string {
  const i = ETAPES.indexOf(c.statut);
  const fini = c.statut === 'livre';

  const timeline = ETAPES.map((e, k) => {
    const cls = k < i ? 'ok' : k === i ? (fini ? 'ok' : 'now') : 'todo';
    return `<li class="${cls}"><b>${esc(LABELS[e])}</b><small>${esc(c.historique[e] ?? 'En attente')}</small></li>`;
  }).join('');

  return `
    <div class="res-head">
      <div><div class="res-num">${esc(c.numero)}</div><h4>${esc(LABELS[c.statut])}</h4></div>
      <span class="badge${fini ? '' : ' alt'}">${fini ? 'Terminé' : 'En cours'}</span>
    </div>
    <dl class="res-meta">
      <div><dt>Expédié de</dt><dd>${esc(c.depart)}</dd></div>
      <div><dt>Destination</dt><dd>${esc(c.arrivee)}</dd></div>
      <div><dt>Poids</dt><dd>${esc(c.poids)}</dd></div>
      <div><dt>Paiement</dt><dd>${esc(c.paiement)}</dd></div>
    </dl>
    <ul class="tl">${timeline}</ul>
    <div class="res-act">
      <a class="btn btn-w" href="${esc(whatsapp)}?text=${encodeURIComponent('Bonjour, question sur mon colis ' + c.numero)}" target="_blank" rel="noopener">Signaler un problème</a>
    </div>`;
}

const introuvable = `
  <div class="track-empty track-err" role="alert">
    <svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><circle cx="12" cy="12" r="10"/><path d="M15 9l-6 6M9 9l6 6"/></svg>
    <div><b>Numéro introuvable.</b><br>Vérifiez le numéro sur votre reçu (format COL-ANNÉE-000000) ou écrivez-nous sur WhatsApp.</div>
  </div>`;

function init() {
  const form = document.querySelector<HTMLFormElement>('#f-track');
  const input = document.querySelector<HTMLInputElement>('#num');
  const vide = document.querySelector<HTMLElement>('#t-empty');
  const res = document.querySelector<HTMLElement>('#t-res');
  if (!form || !input || !vide || !res) return;
  const whatsapp = form.dataset.whatsapp ?? '';

  async function chercher(brut: string) {
    const numero = brut.trim().toUpperCase();
    if (!numero) return;
    const colis = await chercherColis(numero);
    vide!.classList.add('hidden');
    res!.classList.remove('hidden');
    res!.innerHTML = colis ? rendre(colis, whatsapp) : introuvable;
  }

  form.addEventListener('submit', (e) => {
    e.preventDefault();
    void chercher(input.value);
  });

  document.querySelectorAll<HTMLElement>('[data-demo]').forEach((b) =>
    b.addEventListener('click', () => {
      const n = b.dataset.demo ?? '';
      input.value = n;
      void chercher(n);
    }),
  );
}

init();
