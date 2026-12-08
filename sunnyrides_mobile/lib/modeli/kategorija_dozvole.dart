import 'package:sunnyrides_core/sunnyrides_core.dart';

/// Kategorija dozvole iz sifarnika, sa oznakom i opisom.
class KategorijaDozvole {
  const KategorijaDozvole({
    required this.id,
    required this.oznaka,
    required this.opis,
  });

  final int id;
  final String oznaka;
  final String opis;

  factory KategorijaDozvole.izJsona(Map<String, dynamic> json) {
    return KategorijaDozvole(
      id: citajInt(json['id']),
      oznaka: json['oznaka']?.toString() ?? '',
      opis: json['opis']?.toString() ?? '',
    );
  }
}
