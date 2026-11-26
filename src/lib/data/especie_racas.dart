enum EspecieRacas {
  cachorro('Q39367', 'cachorros'),
  gato('Q43577', 'gatos');

  final String idWikidata;
  final String descricao;
  const EspecieRacas(this.idWikidata, this.descricao);
}
