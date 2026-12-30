/// Validates explicit dependencies together with the existing implicit order.
String? graphError(List<Map<String,dynamic>> steps) {
  final edges=<String,Set<String>>{};
  final previous=<String,String>{};
  for(final s in steps){
    final id=s['id'];
    if(id is! String || id.isEmpty || edges.containsKey(id)) return 'Ungültige Schritt-ID.';
    final deps=s['dependsOn']??[];
    if(deps is! List || deps.any((v)=>v is! String)) return 'Ungültige Voraussetzungen.';
    final track='${s['track']??''}'.toLowerCase();
    edges[id]={...deps.cast<String>(),if(previous.containsKey(track)) previous[track]!};
    previous[track]=id;
  }
  final visiting=<String>{}, finished=<String>{};
  bool visit(String id){
    if(finished.contains(id))return true;
    if(!edges.containsKey(id)||!visiting.add(id))return false;
    for(final dep in edges[id]!){if(!visit(dep))return false;}
    visiting.remove(id);finished.add(id);return true;
  }
  return edges.keys.every(visit)?null:'Voraussetzungen enthalten einen Kreis oder einen fehlenden Schritt.';
}

String? trackGraphError(Map<String,Set<String>> edges) {
 final visiting=<String>{}, finished=<String>{};
 bool visit(String n){if(finished.contains(n))return true;if(!edges.containsKey(n)||!visiting.add(n))return false;for(final dep in edges[n]!){if(!visit(dep))return false;}visiting.remove(n);finished.add(n);return true;}
 return edges.keys.every(visit)?null:'Voraussetzungen enthalten einen Kreis oder einen fehlenden Strang.';
}

/// Explicit dependencies override the historical preparation/final phases.
class CookingGraph {
  CookingGraph(Map<String,dynamic> recipe) {
    final steps=recipe['steps'] as List? ?? [];
    final raw=recipe['trackDependencies'];
    parallel=raw is Map || steps.any((s)=>s['track']!=null);
    if(!parallel){edges['']={};return;}
    final names=<String>{};
    if(raw is Map){
      for(final n in (recipe['trackNames'] as List? ?? [])) {names.add(normalize(n));}
      for(final n in raw.keys){names.add(normalize(n));}
    }
    names.addAll(steps.map((s)=>normalize(s['track'])));
    if(names.isEmpty)names.add('vorbereitung');
    if(raw is Map){
      for(final n in names){edges[n]={};}
      for(final entry in raw.entries){edges[normalize(entry.key)]!.addAll((entry.value as List).map(normalize));}
    }else{
      for(final n in ['vorbereitung',...names.where((n)=>n!='vorbereitung'&&n!='abschluss'),'abschluss'].where(names.contains)){
        edges[n]={if(n=='abschluss') ...names.where((x)=>x!=n) else if(n!='vorbereitung'&&names.contains('vorbereitung')) 'vorbereitung'};
      }
    }
  }
  static String normalize(dynamic value){final n='${value??''}'.trim().toLowerCase();return n.isEmpty?'vorbereitung':n;}
  late final bool parallel;
  final edges=<String,Set<String>>{};
  String? get error=>trackGraphError(edges);
  bool allowed(String n,bool Function(String) done){
    final seen=<String>{};
    bool visit(String g){if(!seen.add(g))return false;final deps=edges[g];final ok=deps!=null&&deps.every((d)=>done(d)&&visit(d));seen.remove(g);return ok;}
    return visit(n);
  }
}
