import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

/// Result of a SIMBAD name resolution query.
class SimbadResult {
  final String name;
  final double raDeg;
  final double decDeg;
  final String objectType;
  /// Best available magnitude (V, then G, R, B fallback). Null if none.
  final double? magnitude;

  const SimbadResult({
    required this.name,
    required this.raDeg,
    required this.decDeg,
    required this.objectType,
    this.magnitude,
  });
}

/// SIMBAD condensed otype → human-readable label.
/// Source: https://simbad.cds.unistra.fr/guide/otypes.htx
const _otypeLabels = <String, String>{
  '*': 'Star',
  '**': 'Double or Multiple Star',
  '**?': 'Double or Multiple Star Candidate',
  'a2*': 'alpha2 CVn Variable',
  'a2?': 'alpha2 CVn Variable Candidate',
  'AB*': 'Asymptotic Giant Branch Star',
  'AB?': 'Asymptotic Giant Branch Star Candidate',
  'Ae*': 'Herbig Ae/Be Star',
  'Ae?': 'Herbig Ae/Be Star Candidate',
  'AG?': 'Active Galaxy Nucleus Candidate',
  'AGN': 'Active Galaxy Nucleus',
  'As*': 'Association of Stars',
  'As?': 'Association of Stars Candidate',
  'bC*': 'beta Cep Variable',
  'bC?': 'beta Cep Variable Candidate',
  'bCG': 'Blue Compact Galaxy',
  'BD*': 'Brown Dwarf',
  'BD?': 'Brown Dwarf Candidate',
  'Be*': 'Be Star',
  'Be?': 'Be Star Candidate',
  'BH': 'Black Hole',
  'BH?': 'Black Hole Candidate',
  'BiC': 'Brightest Galaxy in a Cluster',
  'BL?': 'BL Lac Candidate',
  'Bla': 'Blazar',
  'BLL': 'BL Lac',
  'blu': 'Blue Object',
  'BS*': 'Blue Straggler',
  'BS?': 'Blue Straggler Candidate',
  'bub': 'Bubble',
  'BY*': 'BY Dra Variable',
  'BY?': 'BY Dra Variable Candidate',
  'C*': 'Carbon Star',
  'C*?': 'Carbon Star Candidate',
  'C?G': 'Cluster of Galaxies Candidate',
  'cC*': 'Classical Cepheid Variable',
  'Ce*': 'Cepheid Variable',
  'Ce?': 'Cepheid Variable Candidate',
  'CGb': 'Cometary Globule / Pillar',
  'CGG': 'Compact Group of Galaxies',
  'Cl*': 'Cluster of Stars',
  'Cl?': 'Cluster of Stars Candidate',
  'Cld': 'Cloud',
  'ClG': 'Cluster of Galaxies',
  'cm': 'Centimetric Radio Source',
  'cor': 'Dense Core',
  'CV*': 'Cataclysmic Binary',
  'CV?': 'Cataclysmic Binary Candidate',
  'DNe': 'Dark Cloud (nebula)',
  'dS*': 'delta Sct Variable',
  'EB*': 'Eclipsing Binary',
  'EB?': 'Eclipsing Binary Candidate',
  'El*': 'Ellipsoidal Variable',
  'El?': 'Ellipsoidal Variable Candidate',
  'Em*': 'Emission-line Star',
  'EmG': 'Emission-line Galaxy',
  'EmO': 'Emission Object',
  'Er*': 'Eruptive Variable',
  'Er?': 'Eruptive Variable Candidate',
  'err': 'Not an Object (Error, Artefact)',
  'ev': 'Transient Event',
  'Ev*': 'Evolved Star',
  'Ev?': 'Evolved Star Candidate',
  'FIR': 'Far-IR Source',
  'flt': 'Interstellar Filament',
  'G': 'Galaxy',
  'G?': 'Galaxy Candidate',
  'gam': 'Gamma-ray Source',
  'gB': 'Gamma-ray Burst',
  'gD*': 'gamma Dor Variable',
  'GiC': 'Galaxy towards a Cluster of Galaxies',
  'GiG': 'Galaxy towards a Group of Galaxies',
  'GiP': 'Galaxy in Pair of Galaxies',
  'Gl?': 'Globular Cluster Candidate',
  'GlC': 'Globular Cluster',
  'glb': 'Globule (low-mass dark cloud)',
  'gLe': 'Gravitational Lens',
  'gLS': 'Gravitational Lens System',
  'GNe': 'Nebula',
  'GrG': 'Group of Galaxies',
  'Gr?': 'Group of Galaxies Candidate',
  'grv': 'Gravitational Source',
  'GWE': 'Gravitational Wave Event',
  'H2G': 'HII Galaxy',
  'HB*': 'Horizontal Branch Star',
  'HB?': 'Horizontal Branch Star Candidate',
  'HH': 'Herbig-Haro Object',
  'HI': 'HI (21cm) Source',
  'HII': 'HII Region',
  'HS*': 'Hot Subdwarf',
  'HS?': 'Hot Subdwarf Candidate',
  'HV*': 'High Velocity Star',
  'HVC': 'High-velocity Cloud',
  'HXB': 'High Mass X-ray Binary',
  'HX?': 'High Mass X-ray Binary Candidate',
  'IG': 'Interacting Galaxies',
  'IR': 'Infra-Red Source',
  'Ir*': 'Irregular Variable',
  'ISM': 'Interstellar Medium Object',
  'Le?': 'Gravitational Lens Candidate',
  'LeG': 'Gravitationally Lensed Image of a Galaxy',
  'LeI': 'Gravitationally Lensed Image',
  'LeQ': 'Gravitationally Lensed Image of a Quasar',
  'Lev': '(Micro)Lensing Event',
  'LI?': 'Gravitationally Lensed Image Candidate',
  'LIN': 'LINER-type Active Galaxy Nucleus',
  'LM*': 'Low-mass Star',
  'LM?': 'Low-mass Star Candidate',
  'LP*': 'Long-Period Variable',
  'LP?': 'Long-Period Variable Candidate',
  'LS?': 'Gravitational Lens System Candidate',
  'LSB': 'Low Surface Brightness Galaxy',
  'LXB': 'Low Mass X-ray Binary',
  'LX?': 'Low Mass X-ray Binary Candidate',
  'Ma*': 'Massive Star',
  'Ma?': 'Massive Star Candidate',
  'Mas': 'Maser',
  'MGr': 'Moving Group',
  'Mi*': 'Mira Variable',
  'Mi?': 'Mira Variable Candidate',
  'MIR': 'Mid-IR Source',
  'mm': 'Millimetric Radio Source',
  'MoC': 'Molecular Cloud',
  'mR': 'Metric Radio Source',
  'MS*': 'Main Sequence Star',
  'MS?': 'Main Sequence Star Candidate',
  'mul': 'Composite Object, Blend',
  'N*': 'Neutron Star',
  'N*?': 'Neutron Star Candidate',
  'NIR': 'Near-IR Source',
  'No*': 'Classical Nova',
  'No?': 'Classical Nova Candidate',
  'of?': 'Outflow Candidate',
  'OH*': 'OH/IR Star',
  'OH?': 'OH/IR Star Candidate',
  'OpC': 'Open Cluster',
  'Opt': 'Optical Source',
  'Or*': 'Orion Variable',
  'out': 'Outflow',
  'pA*': 'Post-AGB Star',
  'pA?': 'Post-AGB Star Candidate',
  'PaG': 'Pair of Galaxies',
  'PCG': 'Proto Cluster of Galaxies',
  'PCG?': 'Proto Cluster of Galaxies Candidate',
  'Pe*': 'Chemically Peculiar Star',
  'Pe?': 'Chemically Peculiar Star Candidate',
  'Pl': 'Extra-solar Planet',
  'Pl?': 'Extra-solar Planet Candidate',
  'PM*': 'High Proper Motion Star',
  'PN': 'Planetary Nebula',
  'PN?': 'Planetary Nebula Candidate',
  'PoC': 'Part of Cloud',
  'PoG': 'Part of a Galaxy',
  'Psr': 'Pulsar',
  'Pu*': 'Pulsating Variable',
  'Pu?': 'Pulsating Variable Candidate',
  'Q?': 'Quasar Candidate',
  'QSO': 'Quasar',
  'Rad': 'Radio Source',
  'rB': 'Radio Burst',
  'RC*': 'R CrB Variable',
  'RC?': 'R CrB Variable Candidate',
  'reg': 'Region defined in the Sky',
  'RG*': 'Red Giant Branch Star',
  'RB?': 'Red Giant Branch Star Candidate',
  'rG': 'Radio Galaxy',
  'RNe': 'Reflection Nebula',
  'Ro*': 'Rotating Variable',
  'Ro?': 'Rotating Variable Candidate',
  'RR*': 'RR Lyrae Variable',
  'RR?': 'RR Lyrae Variable Candidate',
  'RS*': 'RS CVn Variable',
  'RS?': 'RS CVn Variable Candidate',
  'RV*': 'RV Tauri Variable',
  'RV?': 'RV Tauri Variable Candidate',
  'S*': 'S Star',
  'S*?': 'S Star Candidate',
  's*b': 'Blue Supergiant',
  's*r': 'Red Supergiant',
  's*y': 'Yellow Supergiant',
  's?b': 'Blue Supergiant Candidate',
  's?r': 'Red Supergiant Candidate',
  's?y': 'Yellow Supergiant Candidate',
  'SB*': 'Spectroscopic Binary',
  'SB?': 'Spectroscopic Binary Candidate',
  'SBG': 'Starburst Galaxy',
  'SC?': 'Supercluster of Galaxies Candidate',
  'SCG': 'Supercluster of Galaxies',
  'SFR': 'Star Forming Region',
  'sg*': 'Evolved Supergiant',
  'sg?': 'Evolved Supergiant Candidate',
  'sh': 'Interstellar Shell',
  'smm': 'Sub-Millimetric Source',
  'SN*': 'SuperNova',
  'SN?': 'SuperNova Candidate',
  'SNR': 'SuperNova Remnant',
  'SR?': 'SuperNova Remnant Candidate',
  'St*': 'Stellar Stream',
  'SX*': 'SX Phe Variable',
  'Sy*': 'Symbiotic Star',
  'Sy?': 'Symbiotic Star Candidate',
  'Sy1': 'Seyfert 1 Galaxy',
  'Sy2': 'Seyfert 2 Galaxy',
  'SyG': 'Seyfert Galaxy',
  'TT*': 'T Tauri Star',
  'TT?': 'T Tauri Star Candidate',
  'ULX': 'Ultra-luminous X-ray Source',
  'UX?': 'Ultra-luminous X-ray Source Candidate',
  'UV': 'UV-emission Source',
  'V*': 'Variable Star',
  'V*?': 'Variable Star Candidate',
  'var': 'Variable Source',
  'vid': 'Underdense Region of the Universe',
  'WD*': 'White Dwarf',
  'WD?': 'White Dwarf Candidate',
  'WR*': 'Wolf-Rayet',
  'WR?': 'Wolf-Rayet Candidate',
  'WV*': 'Type II Cepheid Variable',
  'WV?': 'Type II Cepheid Variable Candidate',
  'X': 'X-ray Source',
  'XB*': 'X-ray Binary',
  'XB?': 'X-ray Binary Candidate',
  'Y*O': 'Young Stellar Object',
  'Y*?': 'Young Stellar Object Candidate',
  '?': 'Object of Unknown Nature',
};

/// Resolves astronomical object names to coordinates via SIMBAD TAP.
class SimbadService {
  static const _baseUrl =
      'https://simbad.u-strasbg.fr/simbad/sim-tap/sync';

  static final _dio = Dio(BaseOptions(
    connectTimeout: const Duration(seconds: 10),
    receiveTimeout: const Duration(seconds: 10),
    // Request plain text so error responses (XML) don't crash json parsing.
    responseType: ResponseType.plain,
  ));

  /// Look up an object by name. Returns null if not found or on error.
  static Future<SimbadResult?> resolve(String name) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return null;

    // Use SIMBAD's TAP service with an ADQL query.
    // Join allfluxes to fetch V, G, R, B magnitudes (prefer V).
    final query = "SELECT TOP 1 b.main_id, b.ra, b.dec, b.otype, "
        "f.V, f.G, f.R, f.B "
        "FROM basic AS b "
        "JOIN ident ON b.oid = ident.oidref "
        "LEFT JOIN allfluxes AS f ON b.oid = f.oidref "
        "WHERE ident.id = '${_escapeSql(trimmed)}'";

    try {
      final response = await _dio.get(
        _baseUrl,
        queryParameters: {
          'request': 'doQuery',
          'lang': 'adql',
          'format': 'json',
          'query': query,
        },
      );

      if (response.statusCode != 200) return null;

      final body = response.data as String;
      // Error responses come back as XML — bail out early.
      if (body.trimLeft().startsWith('<')) return null;

      final json = jsonDecode(body) as Map<String, dynamic>;
      final data = json['data'] as List?;
      if (data == null || data.isEmpty) return null;

      final row = data[0] as List;
      final mainId = row[0] as String? ?? trimmed;
      final ra = (row[1] as num?)?.toDouble();
      final dec = (row[2] as num?)?.toDouble();
      final otype = row[3] as String? ?? '';

      if (ra == null || dec == null) return null;

      // Pick best magnitude: V → G → R → B.
      final vMag = (row[4] as num?)?.toDouble();
      final gMag = (row[5] as num?)?.toDouble();
      final rMag = (row[6] as num?)?.toDouble();
      final bMag = (row[7] as num?)?.toDouble();
      final mag = vMag ?? gMag ?? rMag ?? bMag;

      return SimbadResult(
        name: mainId,
        raDeg: ra,
        decDeg: dec,
        objectType: _otypeLabels[otype] ?? otype,
        magnitude: mag,
      );
    } catch (e) {
      debugPrint('SIMBAD lookup failed: $e');
      return null;
    }
  }

  /// Escape single quotes for ADQL string literals.
  static String _escapeSql(String s) => s.replaceAll("'", "''");
}
