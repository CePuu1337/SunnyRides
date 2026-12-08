import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:sunnyrides_core/sunnyrides_core.dart';

import '../../modeli/stavka.dart';
import '../../modeli/tacka.dart';
import '../../modeli/vozilo.dart';
import '../../servisi/katalog_servis.dart';
import '../../stanje/lokacija.dart';
import '../../stanje/navigacija.dart';
import '../../stanje/sesija.dart';
import '../../widgeti/kartica_vozila.dart';
import '../../widgeti/obavjestenje.dart';
import '../../widgeti/polaziste_udaljenosti.dart';
import '../vozila/detalji_vozila_ekran.dart';
import 'filteri.dart';

/// Pretraga ponude: tekst, filteri, poredak i lista rezultata.
class PretragaEkran extends StatefulWidget {
  const PretragaEkran({super.key});

  @override
  State<PretragaEkran> createState() => _PretragaEkranStanje();
}

class _PretragaEkranStanje extends State<PretragaEkran> {
  static const _velicinaStranice = 10;

  late final KatalogServis _katalog;
  late final Navigacija _navigacija;
  late final Lokacija _lokacija;
  late final Sesija _sesija;
  Tacka? _zadnjaTacka;
  int? _zadnjiGrad;

  final _polje = TextEditingController();
  final _skrol = ScrollController();

  Timer? _odgoda;

  Filteri _filteri = const Filteri();
  List<Stavka> _tipovi = const [];
  List<Stavka> _marke = const [];
  List<Stavka> _gradovi = const [];
  List<Stavka> _poslovnice = const [];
  DozvoljeneKategorije? _kategorije;

  final List<Vozilo> _rezultati = [];
  int _stranica = 0;
  int? _ukupno;

  StreamSubscription<TipNotifikacije?>? _odlukaODozvoli;

  bool _ucitavanje = true;
  bool _dopunjavanje = false;
  String? _greska;

  @override
  void initState() {
    super.initState();

    _katalog = KatalogServis(context.read<ApiKlijent>());
    _navigacija = context.read<Navigacija>()..addListener(_naZahtjev);
    _lokacija = context.read<Lokacija>()..addListener(_naPromjenuPolazista);
    _sesija = context.read<Sesija>()..addListener(_naPromjenuPolazista);
    _zadnjiGrad = _sesija.korisnik?.gradId;

    _skrol.addListener(_naSkrol);

    // Kad uposlenik odluci o dozvoli, mijenja se sta klijent smije rezervisati.
    // Ekran se tada sam osvjezi, bez odjave i ponovne prijave.
    _odlukaODozvoli = context.read<NotifikacijeStanje>().odlukaODozvoli.listen(
      (_) => _pripremi(),
    );

    _pripremi();
  }

  @override
  void dispose() {
    _odgoda?.cancel();
    _odlukaODozvoli?.cancel();
    _navigacija.removeListener(_naZahtjev);
    _lokacija.removeListener(_naPromjenuPolazista);
    _sesija.removeListener(_naPromjenuPolazista);
    _skrol.dispose();
    _polje.dispose();
    super.dispose();
  }

  /// Klijent je ukljucio ili iskljucio lokaciju telefona, ili promijenio grad u
  /// profilu, pa se udaljenosti i poredak racunaju od druge tacke.
  void _naPromjenuPolazista() {
    final grad = _sesija.korisnik?.gradId;

    if (_lokacija.tacka == _zadnjaTacka && grad == _zadnjiGrad) {
      return;
    }

    _zadnjaTacka = _lokacija.tacka;
    _zadnjiGrad = grad;
    _trazi();
  }

  /// Zahtjev sa pocetnog ekrana - tekst, tip vozila ili najbliza poslovnica.
  void _naZahtjev() {
    final zahtjev = _navigacija.preuzmiZahtjev();

    if (zahtjev == null) {
      return;
    }

    _polje.text = zahtjev.tekst ?? '';

    setState(() {
      _filteri = _filteri.kopija(
        tekst: zahtjev.tekst,
        tipVozilaId: zahtjev.tipVozilaId,
        poslovnicaId: zahtjev.poslovnicaId,
        // Poslovnica sa pocetnog ekrana moze biti u drugom gradu od ranije
        // odabranog, a ta dva uslova zajedno bi dala praznu listu.
        gradId: zahtjev.poslovnicaId == null ? _filteri.gradId : null,
      );
    });

    _trazi();
  }

  Future<void> _pripremi() async {
    try {
      final rezultati = await Future.wait([
        _katalog.tipoviVozila(),
        _katalog.marke(),
        _katalog.gradovi(),
        _katalog.poslovnice(),
      ]);

      if (!mounted) {
        return;
      }

      setState(() {
        _tipovi = rezultati[0];
        _marke = rezultati[1];
        _gradovi = rezultati[2];
        _poslovnice = rezultati[3];
      });
    } on ApiGreska {
      // Sifarnici su pomoc pri filtriranju. Ako ne stignu, pretraga radi i bez njih.
    }

    await _trazi();
  }

  /// Redni broj zadnje pretrage. Odgovor na stariju pretragu moze stici poslije
  /// novije - kad se brzo tipka ili prebaci sa lokacije na grad - i tada se
  /// odbacuje, da lista ne pokaze rezultate uslova koji vise ne vaze.
  int _brojPretrage = 0;

  Future<void> _trazi() async {
    final broj = ++_brojPretrage;

    setState(() {
      _ucitavanje = true;
      _greska = null;
      _stranica = 0;
    });

    // Obrazlozenje iznad rezultata se trazi uz svaku pretragu, za isti datum
    // preuzimanja. Ucitano jednom, pri otvaranju ekrana, ostajalo bi staro: poslije
    // odluke o dozvoli ili izmjene pravila lista bi se promijenila, a tekst iznad nje
    // bi i dalje tvrdio ono sto vise ne vazi. Ako ne stigne, ostaje prethodni tekst -
    // to je objasnjenje, ne uslov pretrage.
    final kategorije = _katalog
        .mojeKategorije(naDan: _filteri.imaTermin ? _filteri.datumOd : null)
        .then<DozvoljeneKategorije?>((x) => x)
        .onError<ApiGreska>((_, _) => null);

    try {
      final strana = await _upit(0);
      final obrazlozenje = await kategorije;

      if (!mounted || broj != _brojPretrage) {
        return;
      }

      setState(() {
        _rezultati
          ..clear()
          ..addAll(strana.stavke);
        _ukupno = strana.ukupno;
        _kategorije = obrazlozenje ?? _kategorije;
        _ucitavanje = false;
      });
    } on ApiGreska catch (greska) {
      if (!mounted || broj != _brojPretrage) {
        return;
      }

      setState(() {
        _greska = greska.poruka;
        _ucitavanje = false;
      });
    }
  }

  /// Povlacenje za osvjezavanje ponovo cita i lokaciju telefona, ako je
  /// ukljucena. Nova tacka sama pokrene pretragu, pa se ovdje trazi samo kad
  /// lokacija nije ukljucena ili se nije javila.
  Future<void> _osvjezi() async {
    final prije = _lokacija.tacka;
    final poruka = await _lokacija.osvjezi();

    if (poruka != null && mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(poruka)));
    }

    if (_lokacija.tacka == prije) {
      await _trazi();
    }
  }

  Future<Strana<Vozilo>> _upit(int stranica) {
    return _katalog.vozila(
      upit: OsnovniUpit(
        stranica: stranica,
        velicinaStranice: _velicinaStranice,
        sortiranje: _filteri.poredak.vrijednost,
      ),
      modelNaziv: _filteri.tekst,
      tipVozilaId: _filteri.tipVozilaId,
      markaId: _filteri.markaId,
      gradId: _filteri.gradId,
      poslovnicaId: _filteri.poslovnicaId,
      cijenaOd: _filteri.cijenaOd,
      cijenaDo: _filteri.cijenaDo,
      slobodnoOd: _filteri.imaTermin ? _filteri.datumOd : null,
      slobodnoDo: _filteri.imaTermin ? _filteri.datumDo : null,
      lokacija: _lokacija.tacka,
    );
  }

  void _naSkrol() {
    if (_skrol.position.pixels < _skrol.position.maxScrollExtent - 240) {
      return;
    }

    _dopuni();
  }

  Future<void> _dopuni() async {
    final ukupno = _ukupno;

    if (_dopunjavanje || _ucitavanje) {
      return;
    }

    if (ukupno != null && _rezultati.length >= ukupno) {
      return;
    }

    setState(() => _dopunjavanje = true);

    // Ako u medjuvremenu krene nova pretraga, ova stranica pripada staroj.
    final broj = _brojPretrage;

    try {
      final strana = await _upit(_stranica + 1);

      if (!mounted) {
        return;
      }

      if (broj != _brojPretrage) {
        setState(() => _dopunjavanje = false);

        return;
      }

      setState(() {
        _stranica += 1;
        _rezultati.addAll(strana.stavke);
        _ukupno = strana.ukupno ?? _ukupno;
        _dopunjavanje = false;
      });
    } on ApiGreska {
      if (!mounted) {
        return;
      }

      setState(() => _dopunjavanje = false);
    }
  }

  void _naTekst(String tekst) {
    // Upit ide poslije kratke pauze, da se ne salje po jedan zahtjev na svaki znak.
    _odgoda?.cancel();
    _odgoda = Timer(const Duration(milliseconds: 400), () {
      final ocisceno = tekst.trim();

      setState(() {
        _filteri = _filteri.kopija(tekst: ocisceno.isEmpty ? null : ocisceno);
      });

      _trazi();
    });
  }

  Future<void> _otvoriFiltere() async {
    final novi = await showModalBottomSheet<Filteri>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => ListFiltera(
        pocetni: _filteri,
        tipovi: _tipovi,
        marke: _marke,
        gradovi: _gradovi,
        poslovnice: _poslovnice,
      ),
    );

    if (novi == null || !mounted) {
      return;
    }

    setState(() => _filteri = novi);
    await _trazi();
  }

  void _otvoriVozilo(Vozilo vozilo) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => DetaljiVozilaEkran(
          voziloId: vozilo.id,
          datumOd: _filteri.imaTermin ? _filteri.datumOd : null,
          datumDo: _filteri.imaTermin ? _filteri.datumDo : null,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final kategorije = _kategorije;
    final brojFiltera = _filteri.brojAktivnih;

    return Scaffold(
      backgroundColor: Boje.platno,
      appBar: AppBar(
        title: const Text('Pretraga'),
        actions: [
          Stack(
            children: [
              IconButton(
                onPressed: _otvoriFiltere,
                icon: const Icon(Icons.tune),
                tooltip: 'Filteri',
              ),
              if (brojFiltera > 0)
                Positioned(
                  right: 8,
                  top: 8,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    decoration: BoxDecoration(
                      color: Boje.primarnaTamnija,
                      borderRadius: BorderRadius.circular(Zaobljenja.pilula),
                    ),
                    child: Text(
                      '$brojFiltera',
                      style: const TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(Razmaci.l),
            child: TextField(
              controller: _polje,
              onChanged: _naTekst,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: 'Marka ili model, npr. Honda PCX',
                prefixIcon: const Icon(Icons.search, size: 20),
                suffixIcon: _polje.text.isEmpty
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.close, size: 18),
                        onPressed: () {
                          _polje.clear();
                          _naTekst('');
                        },
                      ),
              ),
            ),
          ),
          if (kategorije != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                Razmaci.l,
                0,
                Razmaci.l,
                Razmaci.m,
              ),
              child: kategorije.mozeRezervisati
                  ? Obavjestenje.info(
                      kategorije.obrazlozenje,
                      naslov: 'Prikaz je usklađen sa vašom dozvolom',
                    )
                  : Obavjestenje.upozorenje(
                      kategorije.obrazlozenje,
                      naslov: 'Vozačka dozvola nije spremna',
                    ),
            ),
          _Poredak(
            odabrani: _filteri.poredak,
            ukupno: _ukupno,
            naPromjenu: (poredak) {
              setState(() => _filteri = _filteri.kopija(poredak: poredak));
              _trazi();
            },
          ),
          if (_filteri.poredak == Poredak.najblize)
            const Padding(
              padding: EdgeInsets.fromLTRB(Razmaci.l, 0, Razmaci.s, Razmaci.s),
              child: PolazisteUdaljenosti(),
            ),
          Expanded(
            child: Sadrzaj(
              ucitavanje: _ucitavanje,
              greska: _greska,
              naPonovniPokusaj: _trazi,
              dijete: _rezultati.isEmpty
                  ? PrazanPopis(
                      poruka: brojFiltera > 0 || _filteri.tekst != null
                          ? 'Nema vozila za zadate uslove. Probajte drugi termin '
                                'ili manje filtera.'
                          : 'Trenutno nema vozila u ponudi.',
                      ikona: Icons.search_off,
                      akcija: brojFiltera == 0
                          ? null
                          : OutlinedButton(
                              onPressed: () {
                                setState(
                                  () => _filteri = Filteri(
                                    poredak: _filteri.poredak,
                                  ),
                                );
                                _polje.clear();
                                _trazi();
                              },
                              child: const Text('Poništi filtere'),
                            ),
                    )
                  : RefreshIndicator(
                      onRefresh: _osvjezi,
                      child: ListView.separated(
                        controller: _skrol,
                        padding: const EdgeInsets.fromLTRB(
                          Razmaci.l,
                          0,
                          Razmaci.l,
                          Razmaci.xl,
                        ),
                        itemCount: _rezultati.length + (_dopunjavanje ? 1 : 0),
                        separatorBuilder: (_, _) =>
                            const SizedBox(height: Razmaci.m),
                        itemBuilder: (context, indeks) {
                          if (indeks >= _rezultati.length) {
                            return const Padding(
                              padding: EdgeInsets.all(Razmaci.l),
                              child: Center(child: CircularProgressIndicator()),
                            );
                          }

                          final vozilo = _rezultati[indeks];

                          return KarticaVozila(
                            vozilo: vozilo,
                            ocjena: vozilo.prosjecnaOcjena,
                            naDodir: () => _otvoriVozilo(vozilo),
                          );
                        },
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Poredak extends StatelessWidget {
  const _Poredak({
    required this.odabrani,
    required this.naPromjenu,
    this.ukupno,
  });

  final Poredak odabrani;
  final int? ukupno;
  final ValueChanged<Poredak> naPromjenu;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(Razmaci.l, 0, Razmaci.s, Razmaci.s),
      child: Row(
        children: [
          Expanded(
            child: Text(
              ukupno == null ? '' : '$ukupno ${_oblik(ukupno!)}',
              style: const TextStyle(fontSize: 12.5, color: Boje.tekstPrigusen),
            ),
          ),
          PopupMenuButton<Poredak>(
            initialValue: odabrani,
            onSelected: naPromjenu,
            tooltip: 'Poredak',
            itemBuilder: (context) => [
              for (final poredak in Poredak.values)
                PopupMenuItem<Poredak>(
                  value: poredak,
                  child: Text(poredak.naziv),
                ),
            ],
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: Razmaci.s,
                vertical: Razmaci.xs,
              ),
              child: Row(
                children: [
                  const Icon(Icons.sort, size: 17, color: Boje.tekstBlazi),
                  const SizedBox(width: Razmaci.xs),
                  Text(
                    odabrani.naziv,
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: Boje.tekstBlazi,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// "1 vozilo", "21 vozilo", ali "2 vozila", "5 vozila", "11 vozila".
  static String _oblik(int broj) {
    return broj % 10 == 1 && broj % 100 != 11 ? 'vozilo' : 'vozila';
  }
}
