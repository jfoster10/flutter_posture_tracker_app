import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import 'file_service.dart';
import 'dart:async';
import 'dart:io';
import 'package:path_provider/path_provider.dart';
import 'analyze.dart';
import 'main.dart';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:youtube_player_flutter/youtube_player_flutter.dart';


// Video render helper class
class LazyYoutubePlayer extends StatefulWidget {
  final String videoUrl;

  const LazyYoutubePlayer({super.key, required this.videoUrl});

  @override
  State<LazyYoutubePlayer> createState() => _LazyYoutubePlayerState();
}

class _LazyYoutubePlayerState extends State<LazyYoutubePlayer> {
  YoutubePlayerController? _controller;
  late final String _videoId;
  bool _isPlaying = false;

  @override
  void initState() {
    super.initState();
    _videoId = YoutubePlayerController.convertUrlToId(widget.videoUrl) ?? '';
  }

  void _startVideo() {
    if (_videoId.isEmpty) return;

    setState(() {
      _isPlaying = true;
      _controller = YoutubePlayerController.fromVideoId(
        videoId: _videoId,
        autoPlay: true,
        params: const YoutubePlayerParams(
          showControls: true,
          showFullscreenButton: true,
        ),
      );
    });
  }

  @override
  void dispose() {
    _controller?.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
        if (!_isPlaying || _controller == null) {
      return AspectRatio(
        aspectRatio: 16 / 9,
        child: GestureDetector(
          onTap: _startVideo,
          child: Stack(
            fit: StackFit.expand, // Forces the thumbnail to fill the full 16:9 container
            children: [
              Image.network(
                'https://youtube.com',
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => Container(
                  color: Colors.black87,
                  child: const Icon(Icons.broken_image, color: Colors.white54),
                ),
              ),
              Center( // Keeps the play button centered instead of stretching
                child: Container(
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.7),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                  child: const Icon(
                    Icons.play_arrow,
                    color: Colors.white,
                    size: 40,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }


    return AspectRatio(
      aspectRatio: 16 / 9,
      child: YoutubePlayer(
        controller: _controller!
      ),
    );
  }
}


// Helper function for transposing a matrix
List<List<dynamic>> transpose(List<List<dynamic>> matrix) {
  if (matrix.isEmpty || matrix[0].isEmpty) return [];
  
  int rowCount = matrix.length;
  int colCount = matrix[0].length;

  return List.generate(colCount, (c) {
    return List.generate(rowCount, (r) {
      return matrix[r][c];
    });
  });
}


class Plot extends StatefulWidget {

  final String passedFile;
  const Plot({super.key, required this.passedFile});

  @override
  State<Plot> createState() => _PlotState();
}



class _PlotState extends State<Plot> {

  late String file;
  Future<List<List<dynamic>>>? readCsv;

  final fileService = FileService();

  var videoId1 = '';
  var videoId2 = '';
  var videoId3 = '';

  @override
  void initState(){
    super.initState();
    file = widget.passedFile;
    readCsv = fileService.readCsv(file);
    initFile();
  }

  // Async initialization of file
  void initFile() async {
    try{
      final directory = await getApplicationDocumentsDirectory();
      final resolvedFileObject = File('${directory.path}/$file');
      if (resolvedFileObject.existsSync()) {
        print("File size on page entry: ${resolvedFileObject.lengthSync()} bytes");
      }
    } catch(e) {
      print("Error in metrics: $e");
    }
    /*
    final directory = await getApplicationDocumentsDirectory();
    
    // Path checking
    final filename = file.endsWith('.csv') ? file : '$file.csv';
    final resolvedFile = File('${directory.path}/$filename');

    print("File size on page entry: ${resolvedFile.lengthSync()} bytes");

    // Read file
    setState(() {
      readCsv = fileService.readCsv(filename);
    });*/
  }
  
  @override
  Widget build(BuildContext context) {

    return Scaffold(
      appBar: AppBar(
        title: Text('Plotting page: $file'),
        backgroundColor: Colors.tealAccent
      ),

      body: SingleChildScrollView(
        child: Column(
          spacing: 20,
          children: [
            SizedBox(
              height: 200,
              child: FutureBuilder(
                future: readCsv,
                builder: (context, snapshot) {
                  if(snapshot.hasData && snapshot.data is List<List<dynamic>>){
                    final validRows = snapshot.data!.where((row) => row.length >= 12);

                    final x_data = validRows.map((row) => row[0]).toList(); // Frame Number
                    /*final y_data1 = validRows.map((row) => row[1]).toList(); // Pitch1
                    final y_data2 = validRows.map((row) => row[3]).toList(); // Pitch2
                    final y_data3 = validRows.map((row) => row[5]).toList(); // Difference*/

                    final y_data1 = validRows.map((row) => row[11]).toList(); // upperOffset
                    final y_data2 = validRows.map((row) => row[9]).toList(); // Full Curvature
                    final title_data = validRows.map((row) => row[10]).toList();

                    // ADDED THESE FOR HEIGHT ADJUST
                    final y_data1parsed = y_data1
                      .map((e) => double.tryParse(e.toString()))
                      .whereType<double>();

                    final y_data2parsed = y_data2
                      .map((e) => double.tryParse(e.toString()))
                      .whereType<double>();

                    final y_data1_max = y_data1parsed.cast<num>().reduce(max);
                    final y_data2_max = y_data2parsed.cast<num>().reduce(max);
                    final y_data_max = max(y_data1_max, y_data2_max).ceil().toDouble();

                    double minY = 0;
                    double maxY = max(45, y_data_max); // ADDED FOR MAX HEIGHT ADJUST
                    double mehThreshold = 10;
                    double badThreshold = 25;

                    double stop1 = (mehThreshold-minY)/(maxY-minY);
                    double stop2 = (badThreshold-minY)/(maxY-minY);

                    final points1 = List.generate(
                      x_data.length,
                      (i) => FlSpot(
                        double.parse(x_data[i]),
                        double.parse(y_data1[i]),
                      ),
                    );

                    /*final points2 = List.generate(x_data.length, (i) =>
                      FlSpot(
                        double.parse(x_data[i]),
                        double.parse(y_data2[i]),
                      ),
                    );*/

                    return Column(
                      children: [
                        Text("Angular Deviation (Upper Back):"),
                        Expanded(
                          child: Padding(
                          padding: const EdgeInsets.only(right: 16.0), // Prevents right-edge clipping
                          child: LineChart(
                            LineChartData(
                              minY: minY,
                              maxY: maxY,
                              titlesData: FlTitlesData(
                                show: true,
                                topTitles: const AxisTitles(
                                  sideTitles: SideTitles(showTitles: false),
                                ),
                                rightTitles: const AxisTitles(
                                  sideTitles: SideTitles(showTitles: false),
                                ),
                                bottomTitles: AxisTitles(
                                  axisNameWidget: const Text("Time (s)"), // Appears once for the whole axis
                                  axisNameSize: 16,
                                  sideTitles: SideTitles(showTitles: true, reservedSize: 30),
                                ),
                                leftTitles: AxisTitles(
                                  axisNameWidget: const Text("Absolute Deviation (°)"), // Appears once for the whole axis
                                  axisNameSize: 16,
                                  sideTitles: SideTitles(showTitles: true, reservedSize: 30),
                                ),
                              ),
                              gridData: FlGridData(
                                show: true,
                                drawVerticalLine: false,
                                getDrawingHorizontalLine: (value) => FlLine(
                                  strokeWidth: 1,
                                ),
                              ),
                              lineBarsData: [
                                LineChartBarData(
                                  isCurved: true,
                                  spots: points1,
                                  dotData: FlDotData(show: false),
                                  barWidth: 3,
                                  gradient: LinearGradient(
                                    begin: Alignment.bottomCenter,
                                    end: Alignment.topCenter,
                                    colors: [
                                      Colors.green,  // good
                                      Colors.orange, // meh
                                      Colors.red,    // bad
                                    ],
                                    // normalized thresholds
                                    stops: [
                                      0.0,
                                      stop1,
                                      stop2,
                                    ],
                                  ),
                                ),
                                /*LineChartBarData(
                                  isCurved: true,
                                  spots: points2,
                                  color: Colors.purple.withAlpha(100),
                                  dotData: FlDotData(show: false),
                                ),*/
                              ],
                            ),
                          ),
                        ),
                        ),
                        
                      ],
                    );
                  }
                  else {return CircularProgressIndicator();}
                },
              ),
            ),

            SizedBox(
              height: 200,
              child: FutureBuilder(
                future: readCsv,
                builder: (context, snapshot) {
                  if(snapshot.hasData && snapshot.data is List<List<dynamic>>){
                    final validRows = snapshot.data!.where((row) => row.length >= 12);
                    
                    final x_data = validRows.map((row) => row[0]).toList(); // Frame Number
                    /*final y_data1 = validRows.map((row) => row[2]).toList(); // Roll1
                    final y_data2 = validRows.map((row) => row[4]).toList(); // Roll2
                    final y_data3 = validRows.map((row) => row[6]).toList(); // Difference*/
                    final y_data1 = validRows.map((row) => row[12]).toList(); // lowerOffset
                    final y_data2 = validRows.map((row) => row[9]).toList(); // Full Curvature
                    final title_data = validRows.map((row) => row[10]).toList();

                    // ADDED THESE FOR HEIGHT ADJUST
                    final y_data1parsed = y_data1
                      .map((e) => double.tryParse(e.toString()))
                      .whereType<double>();

                    final y_data2parsed = y_data2
                      .map((e) => double.tryParse(e.toString()))
                      .whereType<double>();

                    final y_data1_max = y_data1parsed.cast<num>().reduce(max);
                    final y_data2_max = y_data2parsed.cast<num>().reduce(max);
                    final y_data_max = max(y_data1_max, y_data2_max).ceil().toDouble();

                    double minY = 0;
                    double maxY = max(45, y_data_max);
                    double mehThreshold = 10;
                    double badThreshold = 25;

                    double stop1 = (mehThreshold-minY)/(maxY-minY);
                    double stop2 = (badThreshold-minY)/(maxY-minY);

                    final points1 = List.generate(
                      x_data.length,
                      (i) => FlSpot(
                        double.parse(x_data[i]),
                        double.parse(y_data1[i]),
                      ),
                    );

                    /*final points2 = List.generate(x_data.length, (i) =>
                      FlSpot(
                        double.parse(x_data[i]),
                        double.parse(y_data2[i]),
                      ),
                    );*/

                    return Column(
                      children: [
                        Text("Angular Deviation (Lower Back):"),
                        Expanded(child: Padding(
                          padding: const EdgeInsets.only(right: 16.0), // Prevents right-edge clipping
                          child: LineChart(
                            LineChartData(
                              minY: minY,
                              maxY: maxY,
                              titlesData: FlTitlesData(
                                show: true,
                                topTitles: const AxisTitles(
                                  sideTitles: SideTitles(showTitles: false),
                                ),
                                rightTitles: const AxisTitles(
                                  sideTitles: SideTitles(showTitles: false),
                                ),
                                bottomTitles: AxisTitles(
                                  axisNameWidget: const Text("Time (s)"), // Appears once for the whole axis
                                  axisNameSize: 16,
                                  sideTitles: SideTitles(showTitles: true, reservedSize: 30),
                                ),
                                leftTitles: AxisTitles(
                                  axisNameWidget: const Text("Absolute Deviation (°)"), // Appears once for the whole axis
                                  axisNameSize: 16,
                                  sideTitles: SideTitles(showTitles: true, reservedSize: 30),
                                ),
                              ),
                              gridData: FlGridData(
                                show: true,
                                drawVerticalLine: false,
                                getDrawingHorizontalLine: (value) => FlLine(
                                  strokeWidth: 1,
                                ),
                              ),
                              lineBarsData: [
                                LineChartBarData(
                                  isCurved: true,
                                  spots: points1,
                                  dotData: FlDotData(show: false),
                                  barWidth: 3,
                                  gradient: LinearGradient(
                                    begin: Alignment.bottomCenter,
                                    end: Alignment.topCenter,
                                    colors: [
                                      Colors.green,  // good
                                      Colors.orange, // meh
                                      Colors.red,    // bad
                                    ],
                                    // normalized thresholds
                                    stops: [
                                      0.0,
                                      stop1,
                                      stop2,
                                    ],
                                  ),
                                ),
                                /*LineChartBarData(
                                  isCurved: true,
                                  spots: points2,
                                  color: Colors.purple.withAlpha(100),
                                  dotData: FlDotData(show: false),
                                ),*/
                              ],
                            ),
                          ),
                        ),
                        ),
                      ],
                    );
                  }
                  else {return CircularProgressIndicator();}
                },
              ),
            ),

            SingleChildScrollView(
              child: FutureBuilder(
                future: readCsv,
                builder: (context, snapshot) {
                  if(snapshot.hasData && snapshot.data is List<List<dynamic>>){

                    final validRows = snapshot.data!.where((row) => row.length > 2).toList();

                    /*final data = transpose(validRows);*/

                    String positionDetails1 = "";
                    String positionDetails2 = "";

                    String averageDetails1 = "";
                    String averageDetails2 = "";

                    double boxSizeSmall = 10;
                    double boxSizeBig = 30;

                    String variationDetails = "";

                    List<List<dynamic>> colorList = [[]];
                    List<List<dynamic>> scoreTable = [[]];
                    List<List<dynamic>> colorLegend = [
                      ["straight", Colors.green],
                      ["relaxed", Colors.yellow],
                      ["forward", Colors.red],
                      ["backward", Colors.blue],
                      ["sideways", Colors.purple],
                    ];

                    List<dynamic> stretches = [];

                    try{
                      final analyze = Analyze(validRows);

                      analyze.getPositionCounts();
                      analyze.getPosSignificances();

                      colorList = analyze.getColorProportions();

                      int sig1 = analyze.mostSignificantIndex();
                      int sig2 = analyze.secondMostSignificantIndex();

                      positionDetails1 = analyze.getSignificantPosition(sig1);
                      averageDetails1 = analyze.getAverageDetails(sig1);

                      if(sig1 != sig2){
                        positionDetails2 = analyze.getSignificantPosition(sig2);
                        averageDetails2 = analyze.getAverageDetails(sig2);
                      }
                      else{
                        positionDetails2 = "Only one significant posture state was identified this session.";
                        boxSizeSmall = 0;
                        boxSizeBig = 0;
                      }
                      
                      

                      variationDetails = analyze.getVariationDetails();
                      scoreTable = analyze.getRating();

                      if(scoreTable.length != 10) {return Text("Improper Score Table: $scoreTable");}

                      // Videos
                      stretches = analyze.getStretches();
                      videoId1 = YoutubePlayerController.convertUrlToId(stretches[0][1]) ?? '';
                      videoId2 = YoutubePlayerController.convertUrlToId(stretches[1][1]) ?? '';
                      videoId3 = YoutubePlayerController.convertUrlToId(stretches[2][1]) ?? '';
                      

                    } catch (e, stackTrace) {
                      print("Analyze failed somehow: $e");
                      print("Stack Trace: $stackTrace");
                      return  Text("Analyze failed somehow: $e");
                    }

                    return FractionallySizedBox(
                      widthFactor:0.9,
                      
                      child: Column(children: [
                        Text("Direction:"),
                        SizedBox(
                          height: 30,
                          width: 300*0.9,
                          child: Row(
                            children: [
                              for (final item in colorList)
                                if (item[2] > 0)
                                  Expanded(
                                    flex: (item[2] as num).toInt(),
                                    child: Container(color: item[1] as Color),  // Indicate different colors for each direction
                                  ),
                            ],
                          ),
                        ),

                        Wrap(
                          spacing: 16.0, // Horizontal gap between legend items
                          runSpacing: 8.0, // Vertical gap if there's more than one row
                          alignment: WrapAlignment.start,
                          children: [
                            for (final item in colorLegend)
                              Row(
                                mainAxisSize: MainAxisSize.min, // Shrinks Row to fit its content
                                children: [
                                  // Color bullet point
                                  Container(
                                    width: 10,
                                    height: 10,
                                    decoration: BoxDecoration(
                                      color: item[1] as Color,
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                  const SizedBox(width: 6), // Gap between dot and text
                                  // Category label
                                  Text(
                                    item[0].toString(),
                                    style: const TextStyle(fontSize: 12),
                                  ),
                                ],
                              ),
                          ],
                        ),
                        SizedBox(
                          height: 30,
                        ),


                        // Messages about significant posture details
                        Text(positionDetails1),
                        const SizedBox(height: 10),
                        Text(averageDetails1),
                        SizedBox(height: 30),
                        Text(positionDetails2),
                        SizedBox(height: boxSizeSmall),
                        Text(averageDetails2),
                        SizedBox(height: boxSizeBig),
                        Text(variationDetails),
                        const SizedBox(height: 30),

                        // Score table
                        Table(
                          border: TableBorder.all(), // Grid lines
                          columnWidths: const {
                            0: FlexColumnWidth(3), // Makes the 1st column (labels) twice as wide
                            1: FlexColumnWidth(2), // 2nd column
                            2: FlexColumnWidth(1), // 3rd column
                          },
                          
                          children: scoreTable.map((row) {
                            return TableRow(
                              children: row.map((cell) {
                                  final displayText = cell is double ? cell.toStringAsFixed(2) : cell.toString().replaceAll('_', ' '); // Based on differing types
                                  return Padding(
                                    padding: const EdgeInsets.all(8.0),
                                    child: Text(displayText),
                                  );
                                }).toList(),
                            );
                          }).toList()),
                        const SizedBox(height: 100),

                        Text("Listed below are some recommended stretches based on your results."),
                        Text(stretches[0][0]),
                        LazyYoutubePlayer(videoUrl: stretches[0][1]),

                        // Video 2
                        Text(stretches[1][0]),
                        LazyYoutubePlayer(videoUrl: stretches[1][1]),

                        // Video 3
                        Text(stretches[2][0]),
                        LazyYoutubePlayer(videoUrl: stretches[2][1]),

                        const SizedBox(height: 100),
                      ]
                      ,), 
                    );
                  }
                  else {return CircularProgressIndicator();}
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  void dispose() {
    super.dispose();
  }
}