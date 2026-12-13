import 'dart:async';
import 'dart:convert';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'voice.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

int? timerSeconds(String text) {
  final n=double.tryParse(text.replaceAll(',', '.'));
  return n==null || !n.isFinite || n<=0 || n>1440 ? null : (n*60).round();
}
class CookPage extends StatefulWidget {
  const CookPage({super.key,required this.recipeId,required this.data,required this.portions});
  final String recipeId;
  final Map<String,dynamic> data;
  final int portions;
  @override State<CookPage> createState()=>_CookPageState();
}
class _CookPageState extends State<CookPage> with WidgetsBindingObserver {
  final storage=const FlutterSecureStorage();
  final tts=FlutterTts();
  final speech=speechEngine;
  bool voiceEnabled=true, foreground=true, starting=false, dialogOpen=false;
  String? voiceProblem;
  String voiceTrace="Noch nichts erkannt";
  String voiceState="Initialisierung";
  bool stopping=false;
  Timer? retry;
  int generation=0;
  bool get canListen=>mounted&&ready&&voiceEnabled&&foreground&&!reading&&!dialogOpen&&step<steps.length;
  int step=-1;
  late int portions=widget.portions;
  bool ready=false, listening=false, reading=false;
  DateTime? deadline;
  int? paused;
  Timer? ticker;
  String get key=>'cook.${widget.recipeId}';
  List get steps=>widget.data['steps'] as List? ?? [];
  int get remaining=>deadline==null?(paused??0):deadline!.difference(DateTime.now()).inSeconds.clamp(0,86400).toInt();
  int? get preset=>step>=0&&step<steps.length?(steps[step]['timerSeconds'] as num?)?.toInt():null;
  String get instruction=>step<0?'Zutaten vorbereiten':step>=steps.length?'Guten Appetit!':'${steps[step]['text']}';
  Future<void> writes=Future.value();
  void persist(){final value=jsonEncode({'step':step,'portions':portions,'deadline':deadline?.millisecondsSinceEpoch,'paused':paused,'signature':jsonEncode(steps)});writes=writes.then((_)=>storage.write(key:key,value:value)).catchError((Object e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Kochfortschritt: $e')));});}
  @override void initState(){super.initState();WidgetsBinding.instance.addObserver(this);WakelockPlus.enable();restore();}
  Future<void> restore() async {try{final raw=await storage.read(key:key);if(!mounted)return;if(raw!=null){final d=jsonDecode(raw);if(d['signature']==jsonEncode(steps)){step=(d['step'] as int).clamp(-1,steps.length).toInt();portions=d['portions'] as int;paused=d['paused'] as int?;if(d['deadline']!=null)deadline=DateTime.fromMillisecondsSinceEpoch(d['deadline']);}}}catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('$e')));}if(!mounted)return;setState(()=>ready=true);ticker=Timer.periodic(const Duration(milliseconds:250),(_)=>tick());tick();scheduleVoice();}
  void tick(){if(!mounted)return;if(deadline!=null&&!DateTime.now().isBefore(deadline!)){setState((){deadline=null;paused=null;});persist();SystemSound.play(SystemSoundType.alert);HapticFeedback.heavyImpact();announce('Die Zeit ist abgelaufen.');ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Timer abgelaufen!')));}else if(deadline!=null)setState((){});}
  @override void didChangeAppLifecycleState(AppLifecycleState state){
    foreground=state==AppLifecycleState.resumed;
    if(foreground){WakelockPlus.enable();tick();scheduleVoice();}else{stopVoice();tts.stop();}
  }
  void move(int delta){final next=(step+delta).clamp(-1,steps.length).toInt();if(next==step)return;setState(()=>step=next);persist();if(step>=steps.length){stopVoice();}else{scheduleVoice();}}
  Future<void> stopVoice() async {generation++;retry?.cancel();if(mounted)setState(()=>listening=false);stopping=true;try{await speech.cancel();}finally{stopping=false;}}
  void scheduleVoice([Duration delay=const Duration(milliseconds: 650)]){
    retry?.cancel();if(!canListen)return;
    retry=Timer(delay,(){if(canListen&&!starting&&!stopping&&!speech.isListening){listen();}else if(canListen){scheduleVoice();}});
  }
  Future<void> read()=>announce(instruction);
  Future<void> announce(String message) async {
    if(reading||!mounted)return;setState(()=>reading=true);
    try{await stopVoice();if(!mounted)return;await tts.setLanguage('de-DE');await tts.awaitSpeakCompletion(true);if(mounted&&foreground)await tts.speak(message);}
    catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('$e')));}
    finally{if(mounted){setState(()=>reading=false);scheduleVoice();}}
  }
  Future<void> listen() async {
    if(!canListen||starting||speech.isListening)return;
    starting=true;final session=++generation;bool handled=false;
    try{
      final ok=await initializeVoice(status:(s){
        if(!mounted||session!=generation)return;
        setState((){voiceState=s;listening=s=='listening';});
        if(s=='done'||s=='notListening')scheduleVoice(const Duration(milliseconds: 900));
      },error:(message,permanent){
        if(!mounted||session!=generation)return;
        setState((){listening=false;voiceProblem=message;});
        if(message.contains('permission')||message.contains('not_allowed')){setState(()=>voiceEnabled=false);return;}
        scheduleVoice(const Duration(seconds:2));
      });
      if(!mounted||session!=generation||!canListen)return;
      if(!ok){setState((){voiceEnabled=false;voiceProblem='Spracherkennung nicht verfügbar';});return;}
      setState((){voiceState='Starte Mikrofon';voiceProblem=null;});
      await speech.listen(localeId:'de_AT',listenFor:const Duration(seconds:30),pauseFor:const Duration(seconds:3),onResult:(r){
        if(!canListen||session!=generation)return;
        final command=r.recognizedWords.toLowerCase().trim().replaceAll(RegExp(r'[.!?,]'),'');
        setState(()=>voiceTrace='${r.recognizedWords}${r.finalResult ? " (final)" : ""}');
        if(handled)return;
        const commands={'weiter','nächster schritt','zurück','vorheriger schritt','wiederholen','vorlesen','timer starten','timer pausieren','timer fortsetzen','wie viel zeit noch','wieviel zeit noch','zutaten'};
        if(!commands.contains(command))return;
        handled=true;
        handleCommand(command);
      });
    }catch(e){if(mounted&&session==generation){setState((){listening=false;voiceProblem='$e';});}}
    finally{starting=false;if(canListen&&retry?.isActive!=true)scheduleVoice();}
  }
  void handleCommand(String command){
    switch(command){
      case 'weiter':case 'nächster schritt':move(1);break;
      case 'zurück':case 'vorheriger schritt':move(-1);break;
      case 'wiederholen':case 'vorlesen':read();break;
      case 'timer starten':if(preset!=null&&preset!>0&&deadline==null&&paused==null)startTimer(preset!);break;
      case 'timer pausieren':if(deadline!=null){setState((){paused=remaining;deadline=null;});persist();}break;
      case 'timer fortsetzen':if(paused!=null)startTimer(paused!);break;
      case 'wie viel zeit noch':case 'wieviel zeit noch':announce(deadline==null&&paused==null?'Kein Timer aktiv.':'Noch ${remaining~/60} Minuten und ${remaining%60} Sekunden.');break;
      case 'zutaten':announce((widget.data['ingredients'] as List? ?? []).map(ingredient).join('. '));break;
    }
  }
  void toggleVoice(){setState((){voiceEnabled=!voiceEnabled;voiceProblem=null;});if(voiceEnabled){scheduleVoice(Duration.zero);}else{stopVoice();}}
  String ingredient(dynamic r){final raw='${r['amount']??''}';final n=double.tryParse(raw.replaceAll(',','.'));final base=widget.data['portions'] as int;final amount=n==null||base<=0?raw:(n*portions/base).toStringAsFixed(3).replaceFirst(RegExp(r'\.?0+$'),'').replaceAll('.',',');return [amount,r['unit'],r['name']].where((v)=>v!=null&&'$v'.isNotEmpty).join(' ');}
  Widget ingredients()=>Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text('$portions Portionen',style:Theme.of(context).textTheme.titleLarge),for(final r in widget.data['ingredients'] as List? ?? []) Padding(padding:const EdgeInsets.symmetric(vertical:6),child:Text(ingredient(r),style:const TextStyle(fontSize:22)))]);
  Future<void> customTimer() async {final c=TextEditingController(text:'5');final seconds=await showDialog<int>(context:context,builder:(ctx)=>AlertDialog(title:const Text('Timer in Minuten'),content:TextField(controller:c,keyboardType:const TextInputType.numberWithOptions(decimal:true)),actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('Abbrechen')),FilledButton(onPressed:(){final n=timerSeconds(c.text);if(n!=null)Navigator.pop(ctx,n);},child:const Text('Start'))]));c.dispose();if(mounted&&seconds!=null)startTimer(seconds);}
  void startTimer(int seconds){setState((){deadline=DateTime.now().add(Duration(seconds:seconds));paused=null;});persist();}
  @override void dispose(){WidgetsBinding.instance.removeObserver(this);ticker?.cancel();retry?.cancel();generation++;speech.cancel();tts.stop();WakelockPlus.disable();super.dispose();}
  @override Widget build(BuildContext context){final active=deadline!=null||paused!=null;final time=remaining;return Scaffold(appBar:AppBar(title:Text('${widget.data['name']}'),actions:[IconButton(tooltip:'Zutaten',onPressed:()=>showModalBottomSheet(context:context,builder:(_)=>SafeArea(child:SingleChildScrollView(padding:const EdgeInsets.all(24),child:ingredients()))),icon:const Icon(Icons.list))]),body:!ready?const Center(child:CircularProgressIndicator()):SafeArea(child:Column(children:[LinearProgressIndicator(value:steps.isEmpty?0:((step+1)/steps.length).clamp(0,1).toDouble()),Expanded(child:ListView(padding:const EdgeInsets.all(24),children:[Text(step<0?'Vorbereitung':step>=steps.length?'Fertig':'Schritt ${step+1} von ${steps.length}',style:Theme.of(context).textTheme.titleLarge),const SizedBox(height:24),Text(instruction,style:const TextStyle(fontSize:32,height:1.35)),if(step<0)ingredients(),const SizedBox(height:24),Wrap(spacing:8,runSpacing:8,children:[OutlinedButton.icon(onPressed:reading?null:read,icon:const Icon(Icons.volume_up),label:const Text('Vorlesen')),OutlinedButton.icon(onPressed:toggleVoice,icon:Icon(voiceEnabled?Icons.mic:Icons.mic_off),label:Text(voiceEnabled?'Sprachsteuerung aus':'Sprachsteuerung ein'))]),Text(voiceProblem??(voiceEnabled?(reading?'Vorlesen – Mikrofon pausiert':listening?'Hört zu …':'Sprachsteuerung wartet …'):'Sprachsteuerung deaktiviert')),Text('Mikrofon: $voiceState',style:Theme.of(context).textTheme.bodySmall),Text('Erkannt: $voiceTrace',style:Theme.of(context).textTheme.bodySmall),const SizedBox(height:20),if(active)...[Text('${time~/60}:${(time%60).toString().padLeft(2,'0')}',style:const TextStyle(fontSize:40)),Wrap(spacing:8,children:[OutlinedButton(onPressed:(){if(deadline!=null){setState((){paused=time;deadline=null;});persist();}else{startTimer(paused!);}},child:Text(deadline!=null?'Pause':'Fortsetzen')),TextButton(onPressed:(){setState((){deadline=null;paused=null;});persist();},child:const Text('Timer beenden'))]) ]else Wrap(spacing:8,children:[if(preset!=null&&preset!>0)FilledButton.icon(onPressed:()=>startTimer(preset!),icon:const Icon(Icons.timer),label:Text('${preset!/60} Min. starten')),OutlinedButton.icon(onPressed:customTimer,icon:const Icon(Icons.timer),label:const Text('Timer einstellen'))]),if(step>=steps.length)TextButton(onPressed:(){setState((){step=-1;deadline=null;paused=null;});persist();scheduleVoice();},child:const Text('Neu beginnen'))])),Padding(padding:const EdgeInsets.all(12),child:Row(children:[Expanded(child:OutlinedButton(onPressed:step<0?null:()=>move(-1),child:const Padding(padding:EdgeInsets.symmetric(vertical:16),child:Text('Zurück')))),const SizedBox(width:12),Expanded(child:FilledButton(onPressed:step>=steps.length?()=>Navigator.pop(context):()=>move(1),child:Padding(padding:const EdgeInsets.symmetric(vertical:16),child:Text(step>=steps.length?'Schließen':step==steps.length-1?'Fertig':'Weiter'))))]))])));}
}
