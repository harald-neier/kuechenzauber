import '../lib/recipe_graph.dart';
void main(){
 final graph=CookingGraph({'trackNames':['A','B','C','D'],'trackDependencies':{'A':[],'B':[],'C':['A','B'],'D':['C']},'steps':[{'track':'A'},{'track':'B'},{'track':'C'},{'track':'D'}]});
 final done=<String>{};
 void check(bool value){if(!value)throw StateError('Unexpected cooking graph state');}
 check(graph.error==null);check(graph.allowed('a',done.contains));check(!graph.allowed('c',done.contains));done.add('a');check(!graph.allowed('c',done.contains));done.add('b');check(graph.allowed('c',done.contains));done.add('c');check(graph.allowed('d',done.contains));done.remove('a');check(!graph.allowed('d',done.contains));
 final legacy=CookingGraph({'steps':[{'track':'Vorbereitung'},{'track':'Sugo'},{'track':'Abschluss'}]});check(!legacy.allowed('sugo',(_)=>false));check(legacy.allowed('sugo',(n)=>n=='vorbereitung'));
}
