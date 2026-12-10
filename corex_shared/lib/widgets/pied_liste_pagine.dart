import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// Pied de liste pour les listes paginees : compteur et bouton « Charger plus ».
///
/// A placer en dernier element du `ListView` (ou sous l'etat « aucun resultat »).
/// Les filtres de recherche ne portent que sur les elements deja charges :
/// tant que [aPlus] est vrai, le bouton reste donc visible meme si le filtre
/// courant n'affiche rien.
class PiedListePagine extends StatelessWidget {
  /// Vrai s'il reste des elements a charger.
  final RxBool aPlus;

  /// Vrai pendant le chargement d'une page.
  final RxBool chargement;

  /// Nombre d'elements actuellement charges (avant filtre).
  final int nbCharges;

  /// Nom des elements au pluriel, pour le compteur (« colis », « clients »...).
  final String libelle;

  final VoidCallback onChargerPlus;

  const PiedListePagine({
    super.key,
    required this.aPlus,
    required this.chargement,
    required this.nbCharges,
    required this.onChargerPlus,
    this.libelle = 'éléments',
  });

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      if (!aPlus.value) {
        if (nbCharges == 0) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 16),
          child: Center(
            child: Text(
              'Fin de la liste · $nbCharges $libelle',
              style: TextStyle(color: Colors.grey[600], fontSize: 12),
            ),
          ),
        );
      }

      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Column(
          children: [
            Text(
              '$nbCharges $libelle chargés',
              style: TextStyle(color: Colors.grey[600], fontSize: 12),
            ),
            const SizedBox(height: 8),
            chargement.value
                ? const SizedBox(
                    height: 24,
                    width: 24,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : OutlinedButton.icon(
                    onPressed: onChargerPlus,
                    icon: const Icon(Icons.expand_more),
                    label: const Text('Charger plus'),
                  ),
          ],
        ),
      );
    });
  }
}
