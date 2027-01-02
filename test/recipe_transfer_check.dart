import 'dart:convert';
import 'dart:io';
import '../lib/recipe_codec.dart';
import '../lib/recipe_graph.dart';

void check(bool value) {
  if (!value) throw StateError('Unexpected recipe file result');
}

void reject(void Function() action) {
  try {
    action();
  } on FormatException {
    return;
  }
  throw StateError('Invalid recipe file was not rejected');
}

void main() {
  final bytes = File('test/fixtures/Nudeln-mit-Tomatensugo.kuechenzauber').readAsBytesSync();
  final imported = decodeRecipeFile(bytes, singleOnly: true);
  final entry = imported.recipes.entries.single;
  check(imported.single);
  check(entry.value['portions'] == 4);
  check(entry.value['ingredients'].length == 7);
  final graph = CookingGraph(entry.value);
  check(graph.error == null);
  check(graph.allowed('nudeln', (_) => false));
  check(graph.allowed('sugo', (_) => false));
  check(!graph.allowed('anrichten', (n) => n == 'sugo'));
  check(graph.allowed('anrichten', (n) => n == 'sugo' || n == 'nudeln'));
  final recipe = {...entry.value, 'sourceUrl': 'https://example.org/rezept'};
  final roundtrip = decodeRecipeFile(utf8.encode(encodeSharedRecipe(entry.key, recipe)));
  check(roundtrip.single && jsonEncode(roundtrip.recipes[entry.key]) == jsonEncode(recipe));
  final backup = utf8.encode(encodeRecipes({entry.key: recipe}));
  check(!decodeRecipeFile(backup).single);
  check(jsonEncode(decodeRecipeFile(backup).recipes[entry.key]) == jsonEncode(recipe));
  reject(() => decodeRecipeFile(backup, singleOnly: true));
  reject(() => decodeRecipeFile(utf8.encode('not a recipe')));
  reject(() => decodeRecipeFile([255], singleOnly: true));
  reject(() => decodeRecipeFile(List.filled(maxRecipeFileBytes+1, 0), singleOnly: true));
  reject(() => decodeRecipeFile(utf8.encode(encodeSharedRecipe('bad/id', recipe))));
  reject(() => decodeRecipeFile(utf8.encode(encodeSharedRecipe(entry.key, {...recipe, 'portions': 0}))));
  reject(() => decodeRecipeFile(utf8.encode(encodeSharedRecipe(entry.key, {...recipe, 'sourceUrl': 'file:///private'}))));
  reject(() => decodeRecipeFile(utf8.encode(encodeSharedRecipe(entry.key, {
    ...recipe,
    'trackDependencies': {'Nudeln':['Anrichten'], 'Sugo':[], 'Anrichten':['Nudeln','Sugo']},
  }))));
  final futureFormat = jsonDecode(encodeSharedRecipe(entry.key, recipe)) as Map;
  futureFormat['version'] = 2;
  reject(() => decodeRecipeFile(utf8.encode(jsonEncode(futureFormat))));
  check(recipeFileName('Rind / Gemüse: süß') == 'Rind _ Gemüse_ süß.kuechenzauber');
  check(recipeFileName('..') == 'Rezept.kuechenzauber');
  check(!recipeFileName(r'file\name').contains(r'\'));
}
