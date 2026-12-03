/// Windows, Android, iOS : il n'y a pas de téléchargement navigateur.
///
/// Les écrans d'export testent `kIsWeb` et passent par leur branche `else`
/// (écriture du fichier puis partage ou ouverture). Cette fonction n'est donc
/// jamais atteinte hors navigateur ; si elle l'était, autant le savoir tout
/// de suite plutôt que d'échouer silencieusement.
void telechargerFichier(List<int> bytes, String nomFichier, String typeMime) {
  throw UnsupportedError(
    'telechargerFichier() est réservé au web. Hors navigateur, écrire le '
    'fichier sur le disque puis le partager ou l\'ouvrir.',
  );
}
