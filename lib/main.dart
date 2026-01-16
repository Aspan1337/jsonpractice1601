import 'package:flutter/material.dart';
import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

void main() => runApp(MaterialApp(
      home: HomeScreen(),
      theme: ThemeData(primarySwatch: Colors.indigo),
      debugShowCheckedModeBanner: false,
    ));

class HomeScreen extends StatefulWidget {
  @override
  _HomeScreenState createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  bool isLoading = false;

  Future<void> startSurvey() async {
    setState(() => isLoading = true);
    try {
      final url = Uri.parse('https://mocki.io/v1/5442cba1-07c8-40c8-932b-6d0debb21a74');
      final response = await http.get(url);

      if (response.statusCode == 200) {
        List<dynamic> data = jsonDecode(utf8.decode(response.bodyBytes));
        List<Map<String, dynamic>> questions = List<Map<String, dynamic>>.from(data);

        Navigator.push(
          context,
          MaterialPageRoute(builder: (context) => SurveyScreen(questions: questions)),
        );
      } else {
        throw "Ошибка сервера: ${response.statusCode}";
      }
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("Ошибка: $e")));
    } finally {
      setState(() => isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Survey App')),
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (isLoading)
              CircularProgressIndicator()
            else ...[
              ElevatedButton.icon(
                icon: Icon(Icons.play_arrow),
                label: Text('Начать новый опрос'),
                onPressed: startSurvey,
                style: ElevatedButton.styleFrom(padding: EdgeInsets.symmetric(horizontal: 30, vertical: 15)),
              ),
              SizedBox(height: 20),
              OutlinedButton.icon(
                icon: Icon(Icons.bar_chart),
                label: Text('Посмотреть аналитику'),
                onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (context) => AnalyticsScreen())),
              ),
            ]
          ],
        ),
      ),
    );
  }
}

class SurveyScreen extends StatefulWidget {
  final List<Map<String, dynamic>> questions;
  SurveyScreen({required this.questions});

  @override
  _SurveyScreenState createState() => _SurveyScreenState();
}

class _SurveyScreenState extends State<SurveyScreen> {
  int index = 0;
  Map<String, dynamic> answers = {};
  final TextEditingController _textController = TextEditingController();

  Future<void> finishSurvey() async {
    var result = {
      'device_id': Platform.localHostname,
      'timestamp': DateTime.now().toIso8601String(),
      'results': widget.questions.map((q) => {
            'id': q['id'],
            'question': q['text'],
            'answer': answers[q['id']] ?? 'Без ответа'
          }).toList(),
    };

    final directory = await getApplicationDocumentsDirectory();
    final file = File('${directory.path}/survey_${DateTime.now().millisecondsSinceEpoch}.json');
    await file.writeAsString(jsonEncode(result));

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: Text('Готово!'),
        content: Text('Результат сохранен в памяти устройства.'),
        actions: [
          TextButton(onPressed: () => Navigator.popUntil(context, (route) => route.isFirst), child: Text('В меню')),
          ElevatedButton(
            onPressed: () => Share.shareXFiles([XFile(file.path)], text: 'Мой ответ на опрос'),
            child: Text('Экспорт JSON'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    var q = widget.questions[index];
    return Scaffold(
      appBar: AppBar(title: Text('Вопрос ${index + 1}/${widget.questions.length}')),
      body: Padding(
        padding: EdgeInsets.all(20),
        child: Column(
          children: [
            LinearProgressIndicator(value: (index + 1) / widget.questions.length),
            SizedBox(height: 30),
            Text(q['text'], style: TextStyle(fontSize: 22, fontWeight: FontWeight.w500)),
            SizedBox(height: 20),
            Expanded(child: _buildAnswerWidget(q)),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                if (index > 0) TextButton(onPressed: () => setState(() => index--), child: Text("Назад")),
                ElevatedButton(
                  onPressed: () {
                    if (index < widget.questions.length - 1) {
                      setState(() {
                        index++;
                        _textController.clear();
                      });
                    } else {
                      finishSurvey();
                    }
                  },
                  child: Text(index == widget.questions.length - 1 ? 'Завершить' : 'Далее'),
                ),
              ],
            )
          ],
        ),
      ),
    );
  }

  Widget _buildAnswerWidget(Map<String, dynamic> q) {
    if (q['type'] == 'single') {
      return ListView(
        children: (q['options'] as List).map((opt) => RadioListTile(
              title: Text(opt),
              value: opt,
              groupValue: answers[q['id']],
              onChanged: (val) => setState(() => answers[q['id']] = val),
            )).toList(),
      );
    } else {
      return TextField(
        controller: _textController,
        decoration: InputDecoration(border: OutlineInputBorder(), hintText: "Ваш ответ..."),
        onChanged: (val) => answers[q['id']] = val,
      );
    }
  }
}

class AnalyticsScreen extends StatelessWidget {
  Future<Map<String, Map<String, int>>> _loadStats() async {
    final directory = await getApplicationDocumentsDirectory();
    final List<FileSystemEntity> files = directory.listSync();
    
    final jsonFiles = files.where((f) => f is File && f.path.contains('survey_')).toList();
    
    print("Отладка: Найдено файлов - ${jsonFiles.length}");

    Map<String, Map<String, int>> stats = {};

    for (var f in jsonFiles) {
      try {
        final String content = await File(f.path).readAsString();
        final Map<String, dynamic> data = jsonDecode(content);
        
        final List results = data['results'] as List;

        for (var res in results) {
          String qText = res['question'];
          String aText = res['answer'].toString();

          if (!stats.containsKey(qText)) {
            stats[qText] = {};
          }
          stats[qText]![aText] = (stats[qText]![aText] ?? 0) + 1;
        }
      } catch (e) {
        print("Ошибка при чтении файла ${f.path}: $e");
      }
    }
    return stats;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text("Аналитика")),
      body: FutureBuilder<Map<String, Map<String, int>>>(
        future: _loadStats(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return Center(child: CircularProgressIndicator());
          }
          
          if (snapshot.hasError) {
            return Center(child: Text("Ошибка: ${snapshot.error}"));
          }

          if (!snapshot.hasData || snapshot.data!.isEmpty) {
            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.folder_open, size: 50, color: Colors.grey),
                  Text("Файлы не найдены или пусты.\nПройдите опрос до конца!"),
                ],
              ),
            );
          }

          final data = snapshot.data!;
          return ListView(
            children: data.entries.map((entry) {
              return Card(
                margin: EdgeInsets.all(10),
                elevation: 3,
                child: Padding(
                  padding: EdgeInsets.all(15),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(entry.key, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Colors.indigo)),
                      Divider(),
                      ...entry.value.entries.map((stat) => Padding(
                        padding: EdgeInsets.symmetric(vertical: 4),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(stat.key),
                            Text("${stat.value} ответа(ов)", style: TextStyle(fontWeight: FontWeight.bold, color: Colors.blue)),
                          ],
                        ),
                      )),
                    ],
                  ),
                ),
              );
            }).toList(),
          );
        },
      ),
    );
  }
}