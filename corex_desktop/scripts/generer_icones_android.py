"""Génère les icônes de lancement Android à partir du logo COREX.

Usage (depuis corex_desktop/) :
    python scripts/generer_icones_android.py

Produit, dans android/app/src/main/res/ :
  - mipmap-*/ic_launcher.png            icône « classique » (Android < 8)
  - mipmap-*/ic_launcher_foreground.png calque avant de l'icône adaptative
  - mipmap-anydpi-v26/ic_launcher.xml   icône adaptative (Android 8+)
  - values/ic_launcher_background.xml   couleur de fond de l'icône adaptative

Le logo source (268x176, paysage, fond blanc opaque) n'est pas carré : il est
recadré sur son contenu puis centré sur un fond blanc. Relancer ce script si le
logo change ; rien d'autre à modifier.

Nécessite Pillow (pip install pillow).
"""

from pathlib import Path

from PIL import Image, ImageDraw

RACINE = Path(__file__).resolve().parent.parent
LOGO = RACINE / "assets" / "img" / "LOGO COREX.png"
RES = RACINE / "android" / "app" / "src" / "main" / "res"

# densité -> facteur dp->px
DENSITES = {"mdpi": 1.0, "hdpi": 1.5, "xhdpi": 2.0, "xxhdpi": 3.0, "xxxhdpi": 4.0}

# Icône adaptative : canevas de 108 dp dont seule la zone centrale de 66 dp est
# garantie visible quel que soit le masque (rond, carré arrondi, goutte...).
# Le logo est paysage et son coin bas-droit (la pointe de la flèche) est le
# point le plus éloigné du centre : 60 dp de large le garde dans le cercle
# visible de 72 dp, avec une petite marge.
ADAPTIVE_DP = 108
ADAPTIVE_LOGO_LARGEUR_DP = 60

# Icône classique : 48 dp, coins arrondis, logo sur ~84 % de la largeur.
LEGACY_DP = 48
LEGACY_LOGO_RATIO = 0.84
LEGACY_RAYON_RATIO = 0.18

BLANC = (255, 255, 255, 255)


def charger_logo_recadre() -> Image.Image:
    """Logo recadré sur son contenu, quasi-blancs ramenés à du blanc pur.

    Le fond du fichier source n'est pas tout à fait uniforme (un coin vaut
    245,242,245) : posé sur du blanc pur, il laisserait un liseré rectangulaire
    visible. On ramène donc à 255 tout pixel dont les trois canaux dépassent 238.
    """
    logo = Image.open(LOGO).convert("RGB")
    px = logo.load()
    w, h = logo.size

    # Boîte englobante du contenu vert (hors fond clair et ombre grise).
    xs, ys = [], []
    for y in range(h):
        for x in range(w):
            r, g, b = px[x, y]
            if g > r + 20 and g > b + 20:
                xs.append(x)
                ys.append(y)
    marge = 4
    boite = (
        max(min(xs) - marge, 0),
        max(min(ys) - marge, 0),
        min(max(xs) + marge + 1, w),
        min(max(ys) + marge + 1, h),
    )
    logo = logo.crop(boite)

    # Le logo source comporte un voile gris-lavande derrière le mot COREX. Sur
    # le logo entier il se fond dans l'image, mais une fois recadré il
    # apparaît comme un rectangle pâle sur le fond blanc de l'icône. On
    # ramène donc à du blanc tout pixel clair et peu saturé (le vert, lui,
    # est très saturé et n'est jamais touché).
    px = logo.load()
    for y in range(logo.height):
        for x in range(logo.width):
            r, g, b = px[x, y]
            clair = min(r, g, b) >= 205
            peu_sature = max(r, g, b) - min(r, g, b) < 40
            if clair and peu_sature:
                px[x, y] = (255, 255, 255)
    return logo.convert("RGBA")


def poser_au_centre(canevas: Image.Image, logo: Image.Image, largeur_px: int) -> None:
    ratio = largeur_px / logo.width
    taille = (largeur_px, max(1, round(logo.height * ratio)))
    redim = logo.resize(taille, Image.LANCZOS)
    x = (canevas.width - redim.width) // 2
    y = (canevas.height - redim.height) // 2
    canevas.paste(redim, (x, y))


def icone_classique(logo: Image.Image, taille: int) -> Image.Image:
    # Rendu à 4x puis réduit : bords arrondis lissés.
    s = taille * 4
    fond = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    masque = Image.new("L", (s, s), 0)
    ImageDraw.Draw(masque).rounded_rectangle(
        (0, 0, s - 1, s - 1), radius=round(s * LEGACY_RAYON_RATIO), fill=255
    )
    carre = Image.new("RGBA", (s, s), BLANC)
    poser_au_centre(carre, logo, round(s * LEGACY_LOGO_RATIO))
    fond.paste(carre, (0, 0), masque)
    return fond.resize((taille, taille), Image.LANCZOS)


def calque_adaptatif(logo: Image.Image, taille: int, densite: float) -> Image.Image:
    # Fond blanc plein (et non transparent) : évite tout liseré autour du logo.
    c = Image.new("RGBA", (taille, taille), BLANC)
    poser_au_centre(c, logo, round(ADAPTIVE_LOGO_LARGEUR_DP * densite))
    return c


def main() -> None:
    logo = charger_logo_recadre()
    print(f"Logo recadré : {logo.size[0]}x{logo.size[1]} px")

    for nom, d in DENSITES.items():
        dossier = RES / f"mipmap-{nom}"
        dossier.mkdir(parents=True, exist_ok=True)

        legacy = icone_classique(logo, round(LEGACY_DP * d))
        legacy.save(dossier / "ic_launcher.png")

        avant = calque_adaptatif(logo, round(ADAPTIVE_DP * d), d)
        avant.save(dossier / "ic_launcher_foreground.png")

        print(f"  {nom:7s} classique {legacy.size[0]:3d}px  adaptatif {avant.size[0]:3d}px")

    anydpi = RES / "mipmap-anydpi-v26"
    anydpi.mkdir(parents=True, exist_ok=True)
    (anydpi / "ic_launcher.xml").write_text(
        '<?xml version="1.0" encoding="utf-8"?>\n'
        '<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">\n'
        '    <background android:drawable="@color/ic_launcher_background"/>\n'
        '    <foreground android:drawable="@mipmap/ic_launcher_foreground"/>\n'
        "</adaptive-icon>\n",
        encoding="utf-8",
    )

    valeurs = RES / "values"
    valeurs.mkdir(parents=True, exist_ok=True)
    (valeurs / "ic_launcher_background.xml").write_text(
        '<?xml version="1.0" encoding="utf-8"?>\n'
        "<resources>\n"
        '    <color name="ic_launcher_background">#FFFFFF</color>\n'
        "</resources>\n",
        encoding="utf-8",
    )

    print("Icônes générées.")


if __name__ == "__main__":
    main()
