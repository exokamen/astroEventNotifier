import '../../settings/domain/user_settings.dart';
import '../../alerts/domain/alert_type.dart';

/// A single reference entry (paper, data source, or software).
class Reference {
  final String label;
  final String? url;
  final String? note;

  const Reference(this.label, {this.url, this.note});
}

// ---------------------------------------------------------------------------
// Scientific papers
// ---------------------------------------------------------------------------

const _mandelAgol = Reference(
  'Mandel & Agol (2002), ApJ 580, L171',
  url: 'https://doi.org/10.1086/345520',
  note: 'Analytic transit light-curve geometry',
);

const _claretBloemen = Reference(
  'Claret & Bloemen (2011), A&A 529, A75',
  url: 'https://doi.org/10.1051/0004-6361/201116451',
  note: 'Limb-darkening coefficients',
);

const _eastmanSiverdGaudi = Reference(
  'Eastman, Siverd & Gaudi (2010), PASP 122, 935',
  url: 'https://doi.org/10.1086/655938',
  note: 'BJD_TDB and HJD timing conversions used by the Time calculator',
);

// ---------------------------------------------------------------------------
// Star catalogs
// ---------------------------------------------------------------------------

const _hipparcos = Reference(
  'Hipparcos Catalogue (ESA 1997)',
  url: 'https://www.cosmos.esa.int/web/hipparcos/catalogues',
  note: 'Finder-chart star positions and magnitudes (via VizieR)',
);

const _gcvs = Reference(
  'General Catalogue of Variable Stars (GCVS)',
  url: 'https://www.sai.msu.su/gcvs/gcvs/',
  note: 'Variable-star types, periods, and magnitudes (via VizieR)',
);

const _aavsoVsx = Reference(
  'AAVSO Variable Star Index (VSX)',
  url: 'https://www.aavso.org/vsx/',
  note: 'Variable-star epoch and period refinements',
);

// ---------------------------------------------------------------------------
// Data services
// ---------------------------------------------------------------------------

const _nasaExoplanetArchive = Reference(
  'NASA Exoplanet Archive (Caltech/IPAC)',
  url: 'https://exoplanetarchive.ipac.caltech.edu/',
  note: 'Confirmed transiting-exoplanet catalog via TAP API',
);

const _simbad = Reference(
  'SIMBAD Astronomical Database (CDS)',
  url: 'https://simbad.u-strasbg.fr/',
  note: 'Object name resolution and classification',
);

const _vizier = Reference(
  'VizieR Catalogue Service (CDS)',
  url: 'https://vizier.cds.unistra.fr/',
  note: 'Star and variable-star catalog queries',
);

const _celestrak = Reference(
  'CelesTrak (T.S. Kelso)',
  url: 'https://celestrak.org/',
  note: 'ISS two-line element sets (TLE)',
);

const _nasaSsd = Reference(
  'NASA JPL Small-Body Database',
  url: 'https://ssd.jpl.nasa.gov/',
  note: 'Comet and asteroid orbital elements',
);

const _openMeteo = Reference(
  'Open-Meteo Weather API',
  url: 'https://open-meteo.com/',
  note: 'Hourly cloud-cover and weather forecasts',
);

const _gcn = Reference(
  'NASA GCN (General Coordinates Network)',
  url: 'https://gcn.nasa.gov/',
  note: 'Gamma-ray burst, gravitational-wave, and transient notices',
);

const _noaaSwpc = Reference(
  'NOAA Space Weather Prediction Center',
  url: 'https://www.swpc.noaa.gov/',
  note: 'Solar-flare and geomagnetic-storm data',
);

const _alerce = Reference(
  'ALeRCE Broker (Förster et al. 2021)',
  url: 'https://alerce.science/',
  note: 'ZTF supernova and nova classifications',
);

const _tns = Reference(
  'IAU Transient Name Server (TNS)',
  url: 'https://www.wis-tns.org/',
  note: 'Official supernova and transient designations',
);

const _d3Celestial = Reference(
  'd3-celestial / celestial_data (D. Hernangómez)',
  url: 'https://github.com/dieghernan/celestial_data',
  note: 'Constellation boundary and stick-figure data',
);

// ---------------------------------------------------------------------------
// Software / libraries
// ---------------------------------------------------------------------------

const _swissEphemeris = Reference(
  'Swiss Ephemeris (Astrodienst AG)',
  url: 'https://www.astro.com/swisseph/',
  note: 'Planetary, solar, and lunar ephemeris computations (AGPL-3.0)',
);

const _sgp4 = Reference(
  'SGP4/SDP4 orbital propagator',
  note: 'ISS orbit propagation from TLE',
);

// ---------------------------------------------------------------------------
// Per-category references
// ---------------------------------------------------------------------------

/// References relevant for a given event category.
List<Reference> referencesForCategory(EventCategory category) {
  return switch (category) {
    EventCategory.meteorShowers => [_swissEphemeris],
    EventCategory.planetRiseSet => [_swissEphemeris],
    EventCategory.issPasses => [_celestrak, _sgp4],
    EventCategory.eclipses => [_swissEphemeris],
    EventCategory.comets => [_nasaSsd, _swissEphemeris],
    EventCategory.asteroids => [_nasaSsd, _swissEphemeris],
    EventCategory.exoplanetTransits => [
      _nasaExoplanetArchive,
      _mandelAgol,
      _claretBloemen,
    ],
    EventCategory.variableStars => [_gcvs, _aavsoVsx],
    EventCategory.customTargets => [_simbad],
  };
}

/// References relevant for a given alert type.
List<Reference> referencesForAlertType(AlertType type) {
  return switch (type) {
    AlertType.grb ||
    AlertType.gw ||
    AlertType.frb ||
    AlertType.supernova =>
      [_gcn],
    AlertType.solarFlare || AlertType.geomagnetic => [_noaaSwpc],
    AlertType.alerceSn || AlertType.alerceNova => [_alerce, _tns],
  };
}

/// All references the app uses, for an "About" screen.
const allReferences = <(String, List<Reference>)>[
  ('Scientific Papers', [_mandelAgol, _claretBloemen, _eastmanSiverdGaudi]),
  ('Ephemeris & Orbital Mechanics', [_swissEphemeris, _sgp4]),
  ('Star Catalogs', [_hipparcos, _gcvs, _aavsoVsx, _d3Celestial]),
  ('Exoplanet Data', [_nasaExoplanetArchive]),
  ('Minor Bodies', [_nasaSsd]),
  ('Satellite Tracking', [_celestrak]),
  ('Transient Alerts', [_gcn, _noaaSwpc, _alerce, _tns]),
  ('Object Databases', [_simbad, _vizier]),
  ('Weather', [_openMeteo]),
];
