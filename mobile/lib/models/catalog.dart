// Catálogo fijo de pilotos y circuitos (tomado de docs/plan.md).
// Son datos del juego, no cuentas de usuario: el "piloto" es solo un personaje.

import 'dart:ui' show Color;

class PilotInfo {
  const PilotInfo(this.id, this.name, this.personality, this.body, this.details);
  final String id; // mismo id que usa el backend (pilot_id)
  final String name;
  final String personality;
  final Color body; // color de la carrocería del trineo
  final Color details; // color de los detalles
}

class TrackInfo {
  const TrackInfo(this.id, this.name, this.ambient, this.difficulty, this.obstacles, this.level);
  final String id; // mismo id que usa el backend (track_id)
  final String name;
  final String ambient;
  final String difficulty;
  final String obstacles;
  final int level; // 1 fácil ... 4 difícil, para mostrar estrellitas
}

const pilots = <PilotInfo>[
  PilotInfo('luna', 'Luna Escarcha', 'Audaz y silenciosa; adora las curvas cerradas', Color(0xFF7FD4F5), Color(0xFFFFFFFF)),
  PilotInfo('pino', 'Don Pino', 'Tranquilo y constante; nunca pierde la calma', Color(0xFF1F6B3A), Color(0xFFE8B923)),
  PilotInfo('chispa', 'Chispa Roja', 'Impulsiva y alegre; acelera siempre a fondo', Color(0xFFD8283A), Color(0xFFFFFFFF)),
  PilotInfo('bruma', 'Bruma', 'Misteriosa; aparece de la nada en las rectas', Color(0xFF6B4FBB), Color(0xFFC9D1D9)),
  PilotInfo('turron', 'Turrón', 'Goloso y bromista; choca, se ríe y sigue', Color(0xFF6F4A2F), Color(0xFFF3E3C3)),
  PilotInfo('estrella', 'Estrella Polar', 'Líder nata; presume de ir primera', Color(0xFFF7C531), Color(0xFF16264A)),
];

const tracks = <TrackInfo>[
  TrackInfo('colina_nevada', 'Colina Nevada', 'Colinas suaves, día claro, abetos nevados', 'Fácil',
      'Curvas amplias, montículos de nieve en los bordes', 1),
  TrackInfo('bosque_de_abetos', 'Bosque de Abetos', 'Bosque con guirnaldas de luces, atardecer', 'Fácil-Media',
      'Troncos caídos, estrechamiento entre abetos', 2),
  TrackInfo('lago_helado', 'Lago Helado', 'Lago congelado, cielo violeta, poco agarre', 'Media',
      'Parches de hielo, grietas, rocas', 3),
  TrackInfo('pueblo_navidad', 'Pueblo de Navidad', 'Aldea nocturna con casitas, luces y regalos gigantes', 'Difícil',
      'Curvas en S entre casas, regalos como barreras', 4),
  TrackInfo('cumbre_aurora', 'Cumbre de la Aurora', 'Cima de montaña con aurora boreal', 'Difícil',
      'Horquillas, pendientes, tramos de hielo', 4),
];

PilotInfo pilotById(String id) =>
    pilots.firstWhere((p) => p.id == id, orElse: () => PilotInfo(id, id, '', const Color(0xFF90A4AE), const Color(0xFFFFFFFF)));

TrackInfo trackById(String id) =>
    tracks.firstWhere((t) => t.id == id, orElse: () => TrackInfo(id, id, '', '', '', 1));

/// Circuitos con modelo 3D que se pueden correr (desde la fase 6 son los cinco).
const playableTrackIds = {'colina_nevada', 'bosque_de_abetos', 'lago_helado', 'pueblo_navidad', 'cumbre_aurora'};
