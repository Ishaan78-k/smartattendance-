import 'package:flutter/material.dart';
import 'api.dart';
import 'theme.dart';

class ClassSageScreen extends StatefulWidget {
  const ClassSageScreen({super.key});
  @override State<ClassSageScreen> createState() => _ClassSageScreenState();
}
class _ClassSageScreenState extends State<ClassSageScreen> {
  final _input = TextEditingController();
  final _scroll = ScrollController();
  final List<Map<String,String>> _messages = [
    {'who':'ClassSage','text':'Ask: Give me Unit 1 DBMS notes, show my attendance, show all my subjects, or show notices.'}
  ];
  bool _busy=false;
  Future<void> _send() async {
    final text=_input.text.trim(); if(text.isEmpty||_busy)return;
    setState(() { _messages.add({'who':'You','text':text}); _busy=true; }); _input.clear();
    try { final r=await Api.I.post('/classsage/chat', {'message':text}) as Map; setState(()=>_messages.add({'who':'ClassSage','text':'${r['answer']}'})); }
    catch(e){setState(()=>_messages.add({'who':'ClassSage','text':Api.I.err(e)}));}
    finally {_busy=false; if(mounted)setState((){}); WidgetsBinding.instance.addPostFrameCallback((_)=>_scroll.animateTo(_scroll.position.maxScrollExtent,duration:const Duration(milliseconds:250),curve:Curves.easeOut));}
  }
  @override
  Widget build(BuildContext context) => Column(
        children: [
          Expanded(
            child: ListView.builder(
              controller: _scroll,
              padding: const EdgeInsets.all(16),
              itemCount: _messages.length,
              itemBuilder: (c, i) {
                final m = _messages[i];
                final mine = m['who'] == 'You';
                return Align(
                  alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
                  child: Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.all(13),
                    constraints: const BoxConstraints(maxWidth: 340),
                    decoration: BoxDecoration(
                      color: mine ? kOrangeSoft : Colors.white,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Text('${m['who']}:\n${m['text']}', style: const TextStyle(height: 1.35)),
                  ),
                );
              },
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  Expanded(child: TextField(controller: _input, onSubmitted: (_) => _send(), decoration: const InputDecoration(hintText: 'Ask ClassSage…'))),
                  const SizedBox(width: 8),
                  IconButton(onPressed: _busy ? null : _send, icon: const Icon(Icons.send, color: kOrange)),
                ],
              ),
            ),
          ),
        ],
      );
  @override void dispose(){_input.dispose();_scroll.dispose();super.dispose();}
}
