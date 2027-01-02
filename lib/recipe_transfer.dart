import 'dart:convert';
import 'package:file_picker/file_picker.dart';
import 'package:share_plus/share_plus.dart';
import 'package:cross_file/cross_file.dart';
import 'package:material_ui/material_ui.dart';
import 'recipe_codec.dart';

export 'recipe_codec.dart';

Future<RecipeImport?> pickRecipes() async {
 final picked=await FilePicker.platform.pickFiles(type:FileType.any,withData:true);
 if(picked==null)return null;
 final file=picked.files.single;
 if(file.size>20*1024*1024 || file.bytes==null)throw const FormatException('Datei zu groß oder nicht lesbar.');
 return decodeRecipeFile(file.bytes!, singleOnly: file.name.toLowerCase().endsWith(recipeExtension));
}
Future<void> shareRecipes(Map<String,dynamic> recipes) async {
 final name='kuechenzauber-${DateTime.now().millisecondsSinceEpoch}.json';
 await SharePlus.instance.share(ShareParams(files:[XFile.fromData(utf8.encode(encodeRecipes(recipes)),mimeType:'application/json',name:name)],fileNameOverrides:[name]));
}
Future<void> shareSingleRecipe(String id, Recipe recipe) async {
  final bytes = utf8.encode(encodeSharedRecipe(id, recipe));
  decodeRecipeFile(bytes, singleOnly: true); // Verify before sharing.
  final name = recipeFileName(recipe['name'] as String);
  await SharePlus.instance.share(ShareParams(
    files: [XFile.fromData(bytes, mimeType: recipeMimeType, name: name)],
    fileNameOverrides: [name],
  ));
}

class RecipeSelection extends StatefulWidget {
 const RecipeSelection({super.key,required this.recipes});
 final Map<String,dynamic> recipes;
 @override State<RecipeSelection> createState()=>_RecipeSelectionState();
}
class _RecipeSelectionState extends State<RecipeSelection> {
 late final selected=widget.recipes.keys.toSet();
 @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:const Text('Rezepte exportieren'),actions:[TextButton(onPressed:()=>setState((){if(selected.length==widget.recipes.length){selected.clear();}else{selected.addAll(widget.recipes.keys);}}),child:const Text('Alle / keine'))]),body:ListView(children:[for(final e in widget.recipes.entries) CheckboxListTile(title:Text(e.value['name'] as String),value:selected.contains(e.key),onChanged:(v)=>setState((){if(v==true){selected.add(e.key);}else{selected.remove(e.key);}}))]),bottomNavigationBar:SafeArea(child:Padding(padding:const EdgeInsets.all(12),child:FilledButton(onPressed:selected.isEmpty?null:()=>Navigator.pop(context,selected.toSet()),child:Text('${selected.length} Rezepte exportieren')))));
}
