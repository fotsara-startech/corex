import gsap from 'gsap';
import { ScrollTrigger } from 'gsap/ScrollTrigger';
import Lenis from 'lenis';

gsap.registerPlugin(ScrollTrigger);

declare global {
  interface Window {
    __corexAnim?: boolean;
  }
}

const reduit = matchMedia('(prefers-reduced-motion: reduce)').matches;
const $ = <T extends Element = HTMLElement>(s: string, r: ParentNode = document) => r.querySelector<T>(s);
const $$ = <T extends Element = HTMLElement>(s: string, r: ParentNode = document) => [...r.querySelectorAll<T>(s)];

/* ------------------------------------------------------------------ */
/* En-tête : transparent sur le héros, opaque ensuite, masqué quand on */
/* descend, réaffiché quand on remonte.                                */
/* ------------------------------------------------------------------ */
const entete = $('[data-header]');
let dernierY = 0;
function majEntete(y: number) {
  if (!entete) return;
  entete.classList.toggle('solid', y > 40);
  entete.classList.toggle('cache', y > dernierY && y > 500 && !document.body.classList.contains('menu-ouvert'));
  dernierY = y;
}

/* Compteurs : 0 -> valeur finale, au format français. */
const formater = (n: number) => Math.round(n).toLocaleString('fr-FR').replace(/\s/g, ' ');
function compteur(el: HTMLElement, delai = 0) {
  const fin = Number(el.dataset.count);
  if (!Number.isFinite(fin)) return;
  const o = { v: 0 };
  el.textContent = '0';
  gsap.to(o, {
    v: fin,
    duration: fin > 100 ? 2.2 : 1.4,
    delay: delai,
    ease: 'power3.out',
    onUpdate: () => (el.textContent = formater(o.v)),
  });
}

if (reduit) {
  addEventListener('scroll', () => majEntete(scrollY), { passive: true });
  majEntete(scrollY);
} else {
  window.__corexAnim = true;

  /* Défilement fluide, synchronisé avec ScrollTrigger */
  const lenis = new Lenis({ lerp: 0.09, wheelMultiplier: 1 });
  lenis.on('scroll', ScrollTrigger.update);
  lenis.on('scroll', ({ scroll }: { scroll: number }) => majEntete(scroll));
  gsap.ticker.add((t) => lenis.raf(t * 1000));
  gsap.ticker.lagSmoothing(0);

  $$<HTMLAnchorElement>('a[href^="#"]').forEach((a) =>
    a.addEventListener('click', (e) => {
      const id = a.getAttribute('href');
      if (!id || id === '#') return;
      const cible = $(id);
      if (!cible) return;
      e.preventDefault();
      lenis.scrollTo(cible, { offset: -10, duration: 1.4 });
    }),
  );

  /* ---------------- Héros : entrée en scène ---------------- */
  const intro = gsap.timeline({ defaults: { ease: 'power4.out' } });
  intro
    .from('[data-hero-media] img', { scale: 1.25, duration: 2.4, ease: 'power3.out' }, 0)
    .to('.hero-titre .l > span', { y: 0, duration: 1.3, stagger: 0.12 }, 0.25)
    .to('[data-hero-el]', { opacity: 1, y: 0, duration: 1, stagger: 0.1 }, 0.7)
    .add(() => $$('.hero-stats [data-count]').forEach((el, i) => compteur(el, i * 0.12)), 1.1);

  // Le héros s'efface en profondeur quand on descend.
  gsap.to('.hero-in', {
    yPercent: -18,
    opacity: 0.2,
    ease: 'none',
    scrollTrigger: { trigger: '.hero', start: 'top top', end: 'bottom top', scrub: true },
  });

  /* ---------------- Apparitions génériques ---------------- */
  $$('[data-reveal]').forEach((el) =>
    gsap.to(el, {
      opacity: 1,
      y: 0,
      duration: 1.1,
      ease: 'power3.out',
      scrollTrigger: { trigger: el, start: 'top 86%', once: true },
    }),
  );

  $$('[data-stagger]').forEach((groupe) =>
    gsap.to(groupe.children, {
      opacity: 1,
      y: 0,
      duration: 1,
      ease: 'power3.out',
      stagger: 0.09,
      scrollTrigger: { trigger: groupe, start: 'top 84%', once: true },
    }),
  );

  /* ---------------- Compteurs hors héros ---------------- */
  $$('[data-count]')
    .filter((el) => !el.closest('.hero'))
    .forEach((el) =>
      ScrollTrigger.create({ trigger: el, start: 'top 88%', once: true, onEnter: () => compteur(el) }),
    );

  /* ---------------- Manifeste : les mots s'allument ---------------- */
  const manifeste = $('[data-manifeste]');
  if (manifeste) {
    gsap.to($$('.w', manifeste), {
      opacity: 1,
      stagger: 0.06,
      ease: 'none',
      scrollTrigger: { trigger: manifeste, start: 'top 78%', end: 'bottom 42%', scrub: 0.6 },
    });
  }

  /* ---------------- Parallaxe des grandes photos ---------------- */
  $$('[data-parallax]').forEach((el) =>
    gsap.fromTo(
      el,
      { yPercent: -8 },
      {
        yPercent: 8,
        ease: 'none',
        scrollTrigger: { trigger: el.parentElement!, start: 'top bottom', end: 'bottom top', scrub: true },
      },
    ),
  );
  $$('[data-parallax-doux] img').forEach((img) =>
    gsap.fromTo(
      img,
      { yPercent: -8 },
      {
        yPercent: 0,
        ease: 'none',
        scrollTrigger: { trigger: img.parentElement!, start: 'top bottom', end: 'bottom top', scrub: true },
      },
    ),
  );

  /* ---------------- Notifications « entreprises » ---------------- */
  const notifs = $$('[data-notif]');
  if (notifs.length) {
    gsap.set(notifs, { opacity: 0, y: 30, scale: 0.92 });
    ScrollTrigger.create({
      trigger: '.entreprises .visuel',
      start: 'top 70%',
      once: true,
      onEnter: () =>
        gsap.to(notifs, { opacity: 1, y: 0, scale: 1, duration: 0.9, ease: 'back.out(1.6)', stagger: 0.35 }),
    });
    // Léger flottement continu
    notifs.forEach((n, i) =>
      gsap.to(n, { y: '-=8', duration: 2.6 + i * 0.4, ease: 'sine.inOut', yoyo: true, repeat: -1, delay: 1.5 + i * 0.3 }),
    );
  }

  /* ---------------- Le voyage d'un colis ---------------- */
  const mm = gsap.matchMedia();

  mm.add('(min-width: 1000px)', () => {
    const pin = $('[data-voyage-pin]');
    const piste = $('[data-voyage-piste]');
    const barre = $('[data-voyage-barre] i');
    const points = $$('[data-voyage-point]');
    if (!pin || !piste) return;

    const distance = () => piste.scrollWidth - document.documentElement.clientWidth;

    const deplacement = gsap.to(piste, {
      x: () => -distance(),
      ease: 'none',
      scrollTrigger: {
        trigger: pin,
        start: 'top top',
        end: () => '+=' + distance(),
        pin: true,
        scrub: 0.7,
        invalidateOnRefresh: true,
        onUpdate: (st) => {
          if (barre) barre.style.transform = `scaleX(${st.progress})`;
          const n = points.length - 1;
          points.forEach((p, i) => p.classList.toggle('actif', st.progress >= i / n - 0.02));
        },
      },
    });

    // Chaque photo « respire » pendant qu'elle traverse l'écran.
    $$('.etape-img img', piste).forEach((img) =>
      gsap.fromTo(
        img,
        { scale: 1.22, xPercent: 6 },
        {
          scale: 1.04,
          xPercent: -6,
          ease: 'none',
          scrollTrigger: {
            trigger: img.parentElement!,
            containerAnimation: deplacement,
            start: 'left right',
            end: 'right left',
            scrub: true,
          },
        },
      ),
    );
  });

  mm.add('(max-width: 999px)', () => {
    $$('.voyage .etape').forEach((el) =>
      gsap.from(el, {
        opacity: 0,
        y: 50,
        duration: 1,
        ease: 'power3.out',
        scrollTrigger: { trigger: el, start: 'top 85%', once: true },
      }),
    );
  });

  // Les polices et images peuvent changer les hauteurs : on recalcule.
  addEventListener('load', () => ScrollTrigger.refresh());
  document.fonts?.ready.then(() => ScrollTrigger.refresh());
}
