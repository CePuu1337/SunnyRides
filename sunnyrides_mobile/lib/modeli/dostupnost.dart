import 'package:sunnyrides_core/sunnyrides_core.dart';

/// Je li vozilo slobodno u zadatom terminu, i ako nije - zasto.
class Dostupnost {
  const Dostupnost({required this.slobodno, required this.razlog});

  final bool slobodno;
  final String razlog;

  factory Dostupnost.izJsona(Map<String, dynamic> json) {
    return Dostupnost(
      slobodno: citajBool(json['slobodno']),
      razlog: json['razlog']?.toString() ?? '',
    );
  }
}
