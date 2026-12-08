/// Greska koju je API opisao, u obliku koji ekran moze prikazati.
///
/// Server salje ProblemDetails i nikad stack trace, pa je [poruka] vec tekst
/// namijenjen korisniku. Aplikacija ga prikazuje kakav jeste umjesto da izmislja
/// svoju verziju - inace bi ista provjera imala dvije formulacije.
class ApiGreska implements Exception {
  ApiGreska({
    required this.status,
    required this.poruka,
  });

  /// HTTP status. Ekran po njemu razlikuje odbijen zahtjev od pada sistema.
  final int status;

  final String poruka;

  @override
  String toString() => poruka;
}
