//import 'dart:io';
//import 'dart:nativewrappers/_internal/vm/lib/math_patch.dart';

import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import 'file_service.dart';
import 'package:collection/collection.dart'; // Gives you firstWhereOrNull
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'dart:async';
import 'dart:convert';
import 'package:csv/csv.dart';
import 'plot.dart';
import 'dart:math';
import 'package:path_provider/path_provider.dart';
import 'dart:io';

// Initial class
class PlotLive extends StatefulWidget {

  final BluetoothDevice device;
  const PlotLive({super.key, required this.device});

  @override
  State<PlotLive> createState() => _PlotLiveState();
}


// State class
class _PlotLiveState extends State<PlotLive> {

  //late Future<List<List<dynamic>>> _readCsv;

  // UUIDs to identify correct device
  static const String SERVICE_UUID = "773e4aa5-3116-408a-b924-6b3af2a81781";
  static const String CHARACTERISTIC_UUID = "43556883-b7ea-4113-a283-29b271092689";

  // Define Bluetooth Subscription
  StreamSubscription<List<int>>? _valueSubscription;

  // rowData = ALL received data | latestData = most recent row | StreamController = broadcast last ten rows of rowData via graphs
  List<List<dynamic>> rowData = [];
  List<List<dynamic>> latestData = [];
  final StreamController<List<List<dynamic>>> csvStreamController = StreamController<List<List<dynamic>>>.broadcast();

  final fileService = FileService();
  final String filename = DateTime.now().toString().replaceAll(' ', '_').replaceAll(':', '-');  // The file name is the time of the current session

  BluetoothCharacteristic? characteristic;

  @override
  void initState(){
    super.initState();
    //_readCsv = fileService.readCsv(file);
    _startListeningToFeed();
  }

  Future<void> _startListeningToFeed() async {
    final directory = await getApplicationDocumentsDirectory();
    final file = File('${directory.path}/$filename.csv');

    try {
      // Locate the correct characteristic
      characteristic = await _findCharacteristic();
      if (characteristic == null) throw Exception("Target characteristic not found");
      
      await characteristic?.setNotifyValue(true);

      writeData([1, 20, 1]); // sampling enabled, vibration threshold=20, vibrations enabled

      // Listen to the stream
      _valueSubscription = characteristic?.lastValueStream.listen((value) async {
        try {
          // Classify row
          final csvRow = _rawDataClassifier(value);
          if (csvRow == null) return;

          // Asynchronous File Write
          final csvRowString = '${csv.encode([csvRow])}\n';
          await file.writeAsString(csvRowString, mode: FileMode.append, flush: false);

          // Update the UI
          if (!mounted) return;
            setState(() {
            rowData.add(csvRow);

            if(rowData.length >= 10){
              latestData = rowData.sublist(rowData.length - 10, rowData.length);
            }
            else{
              latestData = rowData;
            }

            csvStreamController.add(latestData);
          });
        } catch (e) {
          print('Error processing row: $e');
        }
      });
    } catch (e) {
      print('Error setting up feed listener: $e');
    }
  }

  Future<BluetoothCharacteristic?> _findCharacteristic() async {
    try {
      // Check the cache first
      List<BluetoothService> services = await widget.device.discoverServices(subscribeToServicesChanged: true);
      
      // Search for service UUID
      final targetService = services.firstWhereOrNull(
        (s) => s.uuid.toString().toLowerCase() == SERVICE_UUID.toLowerCase()
      );
      if (targetService == null) {
        print("BLE Error: Service $SERVICE_UUID not found");
        return null;
      }

      // Search for characteristic ID
      final targetCharacteristic = targetService.characteristics.firstWhereOrNull(
        (c) => c.uuid.toString().toLowerCase() == CHARACTERISTIC_UUID.toLowerCase()
      );
      if (targetCharacteristic == null) {
        print("BLE Error: Characteristic $CHARACTERISTIC_UUID not found in service");
        return null;
      }

      return targetCharacteristic;
    } catch (e) {
      print("Exception during BLE discovery: $e");
      return null;
    }
  }

  List<dynamic>? _rawDataClassifier(List<int> value) {
    try{
      String strRow = utf8.decode(value);
      var decoded = csv.decode(strRow);
      if (decoded.isEmpty) return null;
      var rawRow = decoded.first;

      List<dynamic> csvRow = List<dynamic>.from(
        rawRow.map<dynamic>((item) => double.tryParse(item.toString()) ?? 0.0) // (item.toString())
      );
      if (csvRow.length < 7) return null;

      //List<dynamic>.from

      // ROW LAYOUT: 0=Index 1=Pitch1 2=Roll1 3=Pitch2 4=Roll2 5=PitchDiff 6=RollDiff
      // Adding: 7=FullPitch 8=FullRoll 9=FullCurvature 10=Position(string) 11=UpperOffset 12=LowerOffset
      csvRow.add(((csvRow[1] as num) + (csvRow[3] as num))/2);          // FullPitch
      csvRow.add((csvRow[2]+csvRow[4])/2);          // FullRoll
      csvRow.add(sqrt(pow(csvRow[5], 2) + pow(csvRow[6],2)));  // FullCurvature

      const threshold = 5;
      const curveThreshold = 20;
      const relaxedThreshold = 7.5;
      switch((csvRow[7], csvRow[8], csvRow[9].abs())){
        case( >= -threshold && <= threshold, >= -threshold && <= threshold, <= curveThreshold):
          csvRow.add("straight");
        case( > threshold, _, <= curveThreshold):
          csvRow.add("forward_lean");
        case( > threshold, _, > curveThreshold):
          csvRow.add("forward_hunch");
        case( < -threshold, _, <= curveThreshold):
          csvRow.add("backward_lean");
        case( < -threshold, _, > curveThreshold):
          csvRow.add("backward_slouch");
        case( >= -threshold && <= threshold, > threshold, <= curveThreshold):
          csvRow.add("right_side_lean");
        case( >= -threshold && <= threshold, > threshold, > curveThreshold):
          csvRow.add("right_side_slouch");
        case( >= -threshold && <= threshold, < -threshold, <= curveThreshold):
          csvRow.add("left_side_lean");
        case( >= -threshold && <= threshold, < -threshold, > curveThreshold):
          csvRow.add("left_side_slouch");
        case( >= -threshold && <= threshold, >= -threshold && <= threshold, >= curveThreshold):
          csvRow.add("relaxed");
        default:
          csvRow.add("unknown");
      }

      var upperOffset = pow(pow(csvRow[1], 2) + (pow(csvRow[2], 2)), 0.5);
      var lowerOffset = pow(pow(csvRow[3], 2) + (pow(csvRow[4], 2)), 0.5);
      csvRow.add(upperOffset);
      csvRow.add(lowerOffset);

      return csvRow;
    } catch (e, stackTrace) {
      print("Computation error: $e");
      print("Stack Trace: $stackTrace");
      return null;
    }
  }

  Future<void> writeData(List<int> data) async {
    if (characteristic == null) return;

    //List<int> bytes = utf8.encode(data);

    await characteristic!.write(data, withoutResponse: false);
  }

  @override
  void dispose() {

    // Write status before leaving
    writeData([0]); // sampling disabled

    // Cancel stream and stop notifications when leaving the screen
    _valueSubscription?.cancel();
    widget.device.disconnect().catchError((e) {
    print('Error disconnecting device on dispose: $e');
    });

    csvStreamController.close();
    super.dispose();
  }
  
  @override
  Widget build(BuildContext context) {

    return Scaffold(
      appBar: AppBar(
        title: Text('Live Feed: ${widget.device.platformName}'),
        backgroundColor: Colors.tealAccent
      ),

      body: Center(
        child: Column(
          children: [
            Text("Angular Deviation (Upper Back):"),
            SizedBox(
              height: 200,
              child: StreamBuilder<List<List<dynamic>>>(
                stream: csvStreamController.stream,
                builder: (context, snapshot) {
                  if(snapshot.hasData && snapshot.data is List<List<dynamic>>){
                    final validRows = snapshot.data!.where((row) => row.length > 2);
                    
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
                    double maxY = max(45, y_data_max);
                    double mehThreshold = 10;
                    double badThreshold = 25;

                    double stop1 = (mehThreshold-minY)/(maxY-minY);
                    double stop2 = (badThreshold-minY)/(maxY-minY);

                    final points1 = List.generate(
                      x_data.length,
                      (i) => FlSpot(
                        x_data[i],
                        // double.parse()
                        y_data1[i],
                      ),
                    );

                    /*final points2 = List.generate(x_data.length, (i) =>
                      FlSpot(
                        x_data[i],
                        y_data2[i],
                      ),
                    );*/

                    return Column(
                      children: [
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.only(right: 16.0), // Prevents right-edge clipping
                            child: LineChart(
                              LineChartData(
                                minY: minY,
                                maxY: maxY,
                                gridData: FlGridData(
                                  show: true,
                                  drawVerticalLine: false,
                                  getDrawingHorizontalLine: (value) => FlLine(
                                    strokeWidth: 1,
                                  ),
                                ),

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
                                    axisNameWidget: const Text("Absolute Deviation (degrees)"), // Appears once for the whole axis
                                    axisNameSize: 16,
                                    sideTitles: SideTitles(showTitles: true, reservedSize: 30),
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
                }
              ),
            ),
            SizedBox(height: 30),
            Text("Angular Deviation (Lower Back):"),
            SizedBox(
              height: 250,
              child: StreamBuilder<List<List<dynamic>>>(
                stream: csvStreamController.stream,
                builder: (context, snapshot) {
                  if(snapshot.hasData && snapshot.data is List<List<dynamic>>){
                    final validRows = snapshot.data!.where((row) => row.length > 2);
                    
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
                        x_data[i],
                        y_data1[i],
                      ),
                    );

                    /*final points2 = List.generate(x_data.length, (i) =>
                      FlSpot(
                        x_data[i],
                        y_data2[i],
                      ),
                    );*/

                    return Column(
                      children: [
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
                                  axisNameWidget: const Text("Absolute Deviation (degrees)"), // Appears once for the whole axis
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
                        SizedBox(height:30),
                        Text("Current Position: ${title_data.last}"),
                      ],
                    );
                  }
                  else {return CircularProgressIndicator();}
                }
              ),
            ),

            ElevatedButton(
              onPressed: () async {
                showDialog(
                  context: context,
                  barrierDismissible: false,
                  builder: (context) => const Center(child: CircularProgressIndicator()),
                );

                await _valueSubscription?.cancel();
                _valueSubscription = null;
                await csvStreamController.close();
                if (!context.mounted) return;

                Navigator.of(context).pop();
                
                Navigator.pushReplacement(
                  context,
                  MaterialPageRoute<void>(
                    builder: (context) => Plot(passedFile: '$filename.csv'),
                  ),
                );
              },
              child: const Text('Load'),
            ),
          ],), 

      ),
    );
  }
}

