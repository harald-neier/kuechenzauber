import 'dart:convert';
import 'recipe_graph.dart';

typedef Recipe = Map<String,dynamic>;
String encodeRecipes(Map<String,dynamic> recipes) => const JsonEncoder.withIndent('  ').convert({'format':'kuechenzauber','version':1,'recipes':recipes.entries.map((e)=>{'id':e.key,'recipe':e.value}).toList()});
Map<String,Recipe> decodeRecipes(String text) {
 final root=jsonDecode(text);
 if(root is! Map || root['format']!='kuechenzauber' || root['version']!=1 || root['recipes'] is! List) {throw const FormatException('Unbekanntes Küchenzauber-Dateiformat.');}
 final result=<String,Recipe>{};
 for(final entry in root['recipes']) {
  if(entry is! Map || entry['id'] is! String || !RegExp(r'^[a-zA-Z0-9_-]{1,128}$').hasMatch(entry['id'] as String) || entry['recipe'] is! Map) {throw const FormatException('Ungültiger Rezeptdatensatz.');}
  final id=entry['id'] as String;
  final r=Map<String,dynamic>.from(entry['recipe'] as Map);
  if(result.containsKey(id) || r['name'] is! String || (r['name'] as String).trim().isEmpty || r['portions'] is! int || r['portions']<1 || r['durationMinutes'] is! int || r['durationMinutes']<0 || r['hashtags'] is! List || !(r['hashtags'] as List).every((v)=>v is String) || r['ingredients'] is! List || !(r['ingredients'] as List).every((v)=>v is Map && v['amount'] is String && v['unit'] is String && v['name'] is String) || r['steps'] is! List || !(r['steps'] as List).every((v)=>v is Map && v['text'] is String && (v['track']==null || v['track'] is String) && (v['timerSeconds']==null || (v['timerSeconds'] is int && v['timerSeconds']>=0)))) {throw const FormatException('Ungültige Rezeptdaten.');}
  final steps=(r['steps'] as List).map((s)=>Map<String,dynamic>.from(s as Map)).toList();
  if(steps.any((s)=>s.containsKey('id')||s.containsKey('dependsOn'))){
    final issue=graphError(steps);
    if(issue!=null)throw FormatException(issue);
  }
  if(steps.any((s)=>(s['estimatedMinutes']!=null&&(s['estimatedMinutes'] is! int||s['estimatedMinutes']<0))||(s['passive']!=null&&s['passive'] is! bool)))throw const FormatException('Ungültige Zeitplanung.');
  final deps=r['trackDependencies'];
  if(deps!=null){
    final names=r['trackNames'];
    if(names is! List || names.any((n)=>n is! String || n.trim().isEmpty) || names.toSet().length!=names.length || deps is! Map || deps.keys.toSet().length!=names.length || !names.every((n)=>deps[n] is List && (deps[n] as List).every((v)=>v is String)) || steps.any((s)=>!names.contains(s['track'])))throw const FormatException('Ungültige Strangdaten.');
    final issue=trackGraphError({for(final n in names.cast<String>())n:(deps[n] as List).cast<String>().toSet()});if(issue!=null)throw FormatException(issue);
  }
  result[id]=r;
 }
 return result;
}

// A single recipe is deliberately distinct from a collection backup.
const recipeExtension = '.kuechenzauber';
const recipeMimeType = 'application/vnd.kuechenzauber.recipe+json';
const maxRecipeFileBytes = 2 * 1024 * 1024;

String encodeSharedRecipe(String id, Recipe recipe) =>
    const JsonEncoder.withIndent('  ').convert({
      'format': 'kuechenzauber-recipe',
      'version': 1,
      'id': id,
      'recipe': recipe,
    });

bool validSourceUrl(String value) {
  final uri = Uri.tryParse(value);
  return value.length <= 2048 && uri != null &&
      (uri.scheme == 'https' || uri.scheme == 'http') &&
      uri.host.isNotEmpty && uri.userInfo.isEmpty;
}

class RecipeImport {
  const RecipeImport(this.recipes, {required this.single});
  final Map<String, Recipe> recipes;
  final bool single;
}

MapEntry<String, Recipe> _validateSharedRecipe(dynamic root) {
  if (root is! Map || root['format'] != 'kuechenzauber-recipe' ||
      root['version'] != 1) {
    throw const FormatException('Keine unterstützte Küchenzauber-Rezeptdatei.');
  }
  final id = root['id'];
  final raw = root['recipe'];
  if (id is! String || !RegExp(r'^[a-zA-Z0-9_-]{1,100}$').hasMatch(id) ||
      raw is! Map) {
    throw const FormatException('Ungültiger Rezeptdatensatz.');
  }
  // Limit graph sizes before the recursive dependency validator runs.
  for (final field in ['steps', 'ingredients', 'hashtags', 'trackNames']) {
    final value = raw[field];
    if (value is List && value.length > (field == 'steps' || field == 'ingredients' ? 500 : 100)) {
      throw const FormatException('Das Rezept enthält zu viele Einträge.');
    }
  }
  final recipe = decodeRecipes(jsonEncode({
    'format': 'kuechenzauber', 'version': 1,
    'recipes': [{'id': id, 'recipe': raw}],
  })).values.single;
  // Validate fields used by the editor and normalize track names consistently.
  final names = recipe['trackNames'];
  if (names != null) {
    if (names is! List || names.isEmpty ||
        names.any((n) => n is! String || n.trim().isEmpty || n != n.trim()) ||
        names.map(CookingGraph.normalize).toSet().length != names.length ||
        recipe['trackDependencies'] is! Map) {
      throw const FormatException('Ungültige Strangdaten.');
    }
  }
  final graph = CookingGraph(recipe);
  if (graph.error != null) throw FormatException(graph.error!);
  final source = recipe['sourceUrl'];
  if (source != null && (source is! String || !validSourceUrl(source))) {
    throw const FormatException('Ungültige Quellen-URL.');
  }
  return MapEntry(id, recipe);
}

RecipeImport decodeRecipeFile(List<int> bytes, {bool singleOnly = false}) {
  if (bytes.length > (singleOnly ? maxRecipeFileBytes : 20 * 1024 * 1024)) {
    throw const FormatException('Datei ist zu groß.');
  }
  final content = utf8.decode(bytes);
  final root = jsonDecode(content);
  if (singleOnly || (root is Map && root['format'] == 'kuechenzauber-recipe')) {
    if (bytes.length > maxRecipeFileBytes) {
      throw const FormatException('Rezeptdatei ist zu groß.');
    }
    final entry = _validateSharedRecipe(root);
    return RecipeImport({entry.key: entry.value}, single: true);
  }
  return RecipeImport(decodeRecipes(content), single: false);
}

String recipeFileName(String title) {
  final safe = title.replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1f]'), '_')
      .replaceAll(RegExp(r'\s+'), ' ').trim().replaceAll(RegExp(r'^\.+|\.+$'), '');
  final short = String.fromCharCodes(safe.runes.take(80));
  return '${short.isEmpty ? "Rezept" : short}$recipeExtension';
}
