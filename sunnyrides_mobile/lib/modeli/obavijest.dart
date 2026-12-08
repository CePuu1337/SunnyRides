import 'package:sunnyrides_core/sunnyrides_core.dart';

/// Javna objava agencije.
class Obavijest {
  const Obavijest({
    required this.id,
    required this.naslov,
    required this.tekst,
    required this.datumObjave,
    this.slikaUrl,
    this.thumbnailUrl,
  });

  final int id;
  final String naslov;
  final String tekst;
  final String? slikaUrl;
  final String? thumbnailUrl;
  final DateTime datumObjave;

  factory Obavijest.izJsona(Map<String, dynamic> json) {
    return Obavijest(
      id: citajInt(json['id']),
      naslov: json['naslov']?.toString() ?? '',
      tekst: json['tekst']?.toString() ?? '',
      slikaUrl: json['slikaUrl']?.toString(),
      thumbnailUrl: json['thumbnailUrl']?.toString(),
      datumObjave: citajDatum(json['datumObjave']),
    );
  }
}
