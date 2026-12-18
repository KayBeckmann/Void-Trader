/// Persönliche Fertigkeiten. Ein Punkt pro vier abgeschlossenen Technologien.
/// Reihenfolge: Voraussetzungen vor Folgeknoten (auch für alte Spielstände).
enum SkillId {
  negotiation('Verhandlungsgeschick', 'Am Dorfmarkt 10 % mehr für den gesamten Verkauf (abgerundet).'),
  analysis('Forschungsgeschick', 'Jede vierte analysierte Probe gibt einen zusätzlichen FP, auch über mehrere Besuche.'),
  craft('Handwerk', 'Sofortrezepte kosten nur eine statt zwei Ausdauer.'),
  broker('Stationshandel', 'Stationen zahlen bis zu 10 % mehr pro Einheit, maximal ihren eigenen Verkaufspreis.', [SkillId.negotiation]),
  geology('Prospektion', 'Bei Gestein und Erz steigt die Probenchance um 10 Prozentpunkte (maximal 95 %).', [SkillId.analysis]),
  gardener('Grüner Daumen', 'Bei der Handernte gibt es eine Nahrung mehr.', [SkillId.craft]),
  pilot('Drohnenführung', 'Drohnen absolvieren ihre Einsätze 10 % schneller.', [SkillId.craft, SkillId.analysis]),
  freight('Disposition', 'Transporter schlagen am Landepad 20 % mehr Ware pro Sekunde um.', [SkillId.broker, SkillId.pilot]),
  engineer('Schiffsingenieurwesen', 'Installierte Schilde laden 15 % schneller.', [SkillId.geology, SkillId.craft]);

  const SkillId(this.label, this.description, [this.requires = const []]);
  final String label;
  final String description;
  final List<SkillId> requires;
}
