import 'dart:math';
import 'package:flutter/material.dart';

class Analyze(List<List<dynamic>> inputData){

  // ROW LAYOUT: 0=Index 7=FullPitch 8=FullRoll 9=FullCurvature 10=Position(string)
  List<List<dynamic>> data = inputData;

  // ROW LAYOUT: 0=Length (of position) 1=Position 2=AvgLargest 3=AvgCurve 4=StdLargest 5=StdCurve 6=Significance 7=RelevantIndex
  List<List<dynamic>> posCounts = [];

  var entropyProportion = 0.0;

  // The two most significant posture states in this file (indexes to refer to them)
  int mostSignificant = 0;
  int secondMostSignificant = 0;

  static const List<String> postures = [
    "straight",
    "relaxed",
    "forward_lean",
    "forward_hunch",
    "backward_lean",
    "backward_slouch",
    "right_side_lean",
    "right_side_slouch",
    "left_side_lean",
    "left_side_slouch"
  ];

  static const varThresh = 3;
  static const minEntropy = 20;
  static const maxEntropy = 40;


  Future<void> getPositionCounts() async {
    posCounts.clear();

    var streak = 1;
    var prevPos = data[0][10];
    var listData = [];

    var left = double.tryParse(data[0][0].toString()) ?? 0.0;
    var right = left;

    void finalizeBlock(){
      if(posCounts.isEmpty || streak == 0){return;}
      print("change");
      posCounts.last[0] = streak;

      // Take averages
      posCounts.last[2] /= streak;
      posCounts.last[3] /= streak;
      print("Averages: ${posCounts.last[2]}, ${posCounts.last[3]}");

      // Take standard deviations
      if(listData.isNotEmpty){
        var stdDevLargest = 0.0;
        var stdDevCurve = 0.0;
        for(var cols in listData){
          stdDevLargest += pow((cols[0] - posCounts.last[2]), 2);
          stdDevCurve += pow((cols[1] - posCounts.last[3]), 2);
        }

        posCounts.last[4] = pow((stdDevLargest/streak), 0.5);
        posCounts.last[5] = pow((stdDevCurve/streak), 0.5);
        print("Standard Deviations: ${posCounts.last[4]}, ${posCounts.last[5]}");
        print("Position: ${posCounts.last[1]}");
        print("Window: $left, $right");
      }
    }

    try {
     for (List<dynamic> row in data){
      
      var largest = max(double.parse(row[7]).abs(), double.parse(row[8]).abs());
      var curve = double.parse(row[9]);
      var pos = row[10];

      if (largest == null || curve == null || pos == null) {
        print("Skipping malformed row: $row");
        continue;
      }

      if(posCounts.isNotEmpty && prevPos == pos){ // Did the position change?
        
        // Tracking for standard deviation
        print("no change");
        listData.add([largest, curve]);

        // If continued in the same position, accumulate measurements for averages
        posCounts.last[2] += largest;
        posCounts.last[3] += curve;
      }
      else{
        finalizeBlock();

        // Reset streak
        streak = 0;
        listData = [[largest, curve]];
        left = right;

        // Initialize tracking for new position
        // streak, position, averages [largest, curve], standard deviations [largest, curve]
        posCounts.add([streak, pos, largest, curve, 0.0, 0.0]);
      }

      prevPos = pos;
      streak++;

      right++;
     }
    print("posCounts: $posCounts");

    } catch (e, stackTrace) {
      print("Computation error: $e");
      print("Stack Trace: $stackTrace");
    } finally{
      finalizeBlock();
      print("Poscounts: $posCounts");
    }
  }


  // ROW LAYOUT: 0=Length (of position) 1=Position 2=AvgLargest 3=AvgCurve 4=StdLargest 5=StdCurve 6=Significance 7=RelevantIndex
  Future<void> getPosSignificances() async{
    try{
      var index = 0;
      var totalLength = data.length;
      var entropy=0.0;

      for(List<dynamic> row in posCounts){
        // Significance value 
        var offset = row[0]*row[2];
        var curve = row[0]*row[3];
        row.add(offset+curve);

        // Relevant index
        var relevantIndex = (offset >= curve) ? 2 : 3;
        row.add(relevantIndex);
        print("Significance Row: $row");

        // Entropy
        if(totalLength > 0){
          double p = row[0]/totalLength;
          if(p > 0){ 
            entropy -= p*(log(p)/log(2));
          }
        }

        // First and Second most significant position indexes
        if(row[6] >= posCounts[mostSignificant][6]){
          secondMostSignificant = mostSignificant;
          mostSignificant = index;
        }
        index++;
      }

      /*var numBlocks = posCounts.length;
      entropyProportion = entropy/(log(numBlocks)/log(2));*/

      final Map<String, double> stateTotals = {
        for (final state in postures) state: 0.0,
      };

      for (final row in posCounts) {
        final String state = row[1].toString();
        final double blockLen = (row[0] as num).toDouble();
        if (stateTotals.containsKey(state)) {
          stateTotals[state] = stateTotals[state]! + blockLen;
        } else {
          stateTotals[state] = blockLen; // fallback if an unexpected label appears
        }
      }

      final double totalTime = stateTotals.values.fold(0.0, (a, b) => a + b);
      final int numStates = stateTotals.length;

      double rawEntropy = 0.0;
      if (totalTime > 0 && numStates > 1) {
        for (final count in stateTotals.values) {
          if (count > 0) {
            final double p = count / totalTime;
            rawEntropy -= p * (log(p) / log(2));
          }
        }
        final double maxEntropy = log(numStates) / log(2);
        entropyProportion = maxEntropy > 0 ? (rawEntropy / maxEntropy) : 0.0;
      } else {
        entropyProportion = 0.0;
      }


      print("Entropy Proportion: $entropyProportion");
      print("Most Significant: $mostSignificant");
      print("Second Most Significant: $secondMostSignificant");
    } catch (e, stackTrace) {
      print("Computation error: $e");
      print("Stack Trace: $stackTrace");
    }
  }

  int mostSignificantIndex(){
    return mostSignificant;
  }
  int secondMostSignificantIndex(){
    return secondMostSignificant;
  }

  String getSignificantPosition(int rowIndex) {
    if(rowIndex < 0 || rowIndex > posCounts.length){
      return "Invalid index";
    }

    var pos = posCounts[rowIndex][1].replaceAll('_', ' ');
    var length = posCounts[rowIndex][0];
  
    if(rowIndex == mostSignificant){
      return "Your most significant posture state was $pos, lasting $length seconds.";
    }
    else if(rowIndex == secondMostSignificant){
      return "You also remained in the $pos position for $length seconds.";
    }
    else{
      return "Irrelevant input";
    }
  }

  String getAverageDetails(int rowIndex){
    if(rowIndex < 0 || rowIndex > posCounts.length){
      return "Invalid index";
    }

    var offset = posCounts[rowIndex][2].round();
    var curve = posCounts[rowIndex][3].round();

    const minOff = 5;
    const maxOff = 15;
    const minCurve = 20;
    const maxCurve = 40;

    try{
      switch((offset, curve)){
        case( < minOff, < minCurve):{
          return "You held a decent posture with average lean $offset° and curvature $curve°.";
        }
        case( >= minOff && <= maxOff, < minCurve):{
          return "A noticeable average lean of $offset° was present with minimal curvature.";
        }
        case( > maxOff, < minCurve):{
          return "Although curvature was minimal, you had a significant average lean of $offset°.";
        }
        case( < minOff, >= minCurve && <= maxCurve):{
          return "You were centered, but had a noticeable average curvature of $curve°.";
        }
        case( >= minOff && <= maxOff, >= minCurve && <= maxCurve):{
          return "You had a moderate average lean and curvature of $offset° and $curve° respectively.";
        }
        case( > maxOff, >= minCurve && <= maxCurve):{
          return "You had a highly significant lean of $offset°, as well as a noticeable curvature of $curve°.";
        }
        case( < minOff, > maxCurve):{
          return "You were centered, but had an unusually high spinal curvature of $curve°.";
        }
        case( >= minOff && <= maxOff, > maxCurve):{
          return "You had a very high spinal curvature of $curve°, with a moderate lean of $offset° as well.";
        }
        case( > maxOff, > maxCurve):{
          return "The position you maintained was highly abnormal, with an average lean of $offset° and a curvature of $curve°.";
        }
        default:{
          return "You had an average lean of $offset° and a curvature of $curve°.";
        }
      }
    }catch (e, stackTrace) {
      print("Computation error: $e");
      print("Stack Trace: $stackTrace");
      return("$e");
    }
  }

  String getVariationDetails() {
    try{
      if (posCounts.isEmpty) {
        return "Not enough posture data to evaluate variation.";
      }
      var sigRow1 = posCounts[mostSignificant];
      var sigRow2 = posCounts[secondMostSignificant];
      var std1 = max(sigRow1[4], sigRow1[5]).toDouble();
      var std2 = max(sigRow2[4], sigRow2[5]).toDouble();
      var avgStd = (std1+std2)/2;
      final int stdDeg = avgStd.isFinite ? avgStd.round() : 0;

      /*var varCoeff = 0;
      const double minMeanThreshold = 0.5;
      var meanLargest = (posCounts[mostSignificant][2]+posCounts[secondMostSignificant][2])/2;
      if(meanLargest > minMeanThreshold){
        var rawCv = (avgStd/sigRow1[2]*100).round();
        if (rawCv.isFinite) {
          varCoeff = rawCv.round();
        }
      }*/
      var entropy = entropyProportion.isFinite? (entropyProportion * 100).round() : 0;

      switch((stdDeg, entropy)) {
        case(< varThresh, < minEntropy):{
          return "Your position remained consistent with position entropy at only $entropy%. However, it's worth noting that remaining in a single position too long can result in static muscle fatigue, especially if that position is abnormal.";
        }
        case(< varThresh, >= minEntropy && <= maxEntropy):{
          return "You shifted positions at a rate of $entropy%. This is a reasonable place to be, as it gives your muscles time to readjust.";
        }
        case(< varThresh, > maxEntropy):{
          return "You shifted positions at a rate of $entropy%, indicating you moved around frequently. However, your most significant position had minimal variation ($stdDeg°).";
        }
        case(>= varThresh, < minEntropy):{
          return "You rarely switched posture states at a rate of $entropy%, but within your significant posture state there was high deviation present ($stdDeg°). This can be an indicator of weak back muscles. If need be, it's perfectly fine to shift positions more often and give them a break.";
        }
        case(>= varThresh, >= minEntropy && <= maxEntropy):{
          return "You switched posture states at a decent rate of $entropy%, but within your significant posture state there was high deviation present ($stdDeg°). This is an indicator of weak back muscles.";
        }
        case(>= varThresh, > maxEntropy):{
          return "You shifted positions frequently at $entropy%, and your most significant position also had high variation ($stdDeg°). This indicates an unstable posture.";
        }
        default:{
          return "STD: $stdDeg%, Position Entropy: $entropy";
        }
      }
    }
    catch (e, stackTrace) {
      print("Computation error: $e");
      print("Stack Trace: $stackTrace");
      return("$e");
    }
  }

  // ROW LAYOUT: 0=Length (of position) 1=Position 2=AvgLargest 3=AvgCurve 4=StdLargest 5=StdCurve 6=Significance 7=RelevantIndex
  List<List<dynamic>> getRating(){
    double rating = 0.0;

    List<dynamic> sigRow1 = posCounts[mostSignificant];
    List<dynamic> sigRow2 = posCounts[secondMostSignificant];

    // Average tests
    double largest1 = (sigRow1[2] > 20) ? 0.0:((sigRow1[2] > 10) ? 0.5:1.0);
    double largest2 = (sigRow2[2] > 20) ? 0.0:((sigRow2[2] > 10) ? 0.5:1.0);
    //double largestScore = (largest1 + largest2)/2;

    double curve1 =   (sigRow1[3] > 30) ? 0.0:((sigRow1[3] > 15) ? 0.5:1.0);
    double curve2 =   (sigRow2[3] > 30) ? 0.0:((sigRow2[3] > 15) ? 0.5:1.0);
    //double curveScore = (curve1 + curve2)/2.0;

    double entropyScore;
    switch(entropyProportion){
      case(>= minEntropy/100 && <= maxEntropy/100): {
        entropyScore = 1.0;
      }
      case (< 0.2): {
        entropyScore = 0.5;
      }
      case (> 0.5): {
        entropyScore = 0.0;
      }
      default:{
        entropyScore = 0.0;
      }
    }

    double postureScore1;
    switch(sigRow1[1]){
      case(== "straight"):{
        postureScore1 = 1.0;
      }
      case(== "relaxed" || == "forward_lean" || == "backward_lean"):{
        postureScore1 = 0.75;
      }
      case(== "right_side_lean" || == "left_side_lean"):{
        postureScore1 = 0.5;
      }
      case(== "right_side_slouch" || == "left_side_slouch"): {
        postureScore1 = 0.25;
      }
      case(== "forward_hunch" || == "backward_slouch"): {
        postureScore1 = 0.0;
      }
      default: {
        postureScore1 = 0.0;
      }
    }

    double postureScore2;
    switch(sigRow2[1]){
      case(== "straight"):{
        postureScore2 = 1.0;
      }
      case(== "relaxed" || == "forward_lean" || == "backward_lean"):{
        postureScore2 = 0.75;
      }
      case(== "right_side_lean" || == "left_side_lean"):{
        postureScore2 = 0.5;
      }
      case(== "right_side_slouch" || == "left_side_slouch"): {
        postureScore2 = 0.25;
      }
      case(== "forward_hunch" || == "backward_slouch"): {
        postureScore2 = 0.0;
      }
      default: {
        postureScore2 = 0.0;
      }
    }
    
    var std1 = max(sigRow1[4], sigRow1[5]).toDouble();
    var std2 = max(sigRow2[4], sigRow2[5]).toDouble();
    var avgStd = (std1+std2)/2;
    final int stdDeg = avgStd.isFinite ? avgStd.round() : 0;
    /*var varCoeff = 0;
      const double minMeanThreshold = 0.5;
      var meanLargest = (posCounts[mostSignificant][2]+posCounts[secondMostSignificant][2])/2;
      if(meanLargest > minMeanThreshold){
        var rawCv = (avgStd/sigRow1[2]*100).round();
        if (rawCv.isFinite) {
          varCoeff = rawCv.round();
        }
      }*/
    var scoreVar = 0.0;

    switch(stdDeg){
      case(== 0 || < 1):{
        scoreVar = 0.75;
      }
      case (>= 1 && < 3):{
        scoreVar = 1.0;
      }
      case( >= 3 && < 4):{
        scoreVar = 0.5;
      }
      case(>= 4):{
        scoreVar = 0.0;
      }
    }

    var entropy = entropyProportion.isFinite? (entropyProportion * 100).round() : 0;

    rating = largest1 + largest2 + curve1 + curve2 + scoreVar + entropyScore + postureScore1 + postureScore2;

    var table = [
      ["Category", "Result", "Score"],              
      ["Posture 1", sigRow1[1], postureScore1*1.25],                                   // Posture 1
      ["Lean (Pos. 1)", "${sigRow1[2].round()}°", largest1*1.25],                                    // Average (sig1)
      ["Curvature (Pos. 1)", "${sigRow1[3].round()}°", curve1*1.25],                                 // Curvature (sig1)
      ["Posture 2", sigRow2[1], postureScore2*1.25],                                   // Posture 2
      ["Lean (Pos. 2)", "${sigRow2[2].round()}°", largest2*1.25],                                    // Average (sig2)
      ["Curvature (Pos. 2)", "${sigRow2[3].round()}°", curve2*1.25],                                 // Curvature (sig2)
      ["Variation within Postures", "$stdDeg°", scoreVar*1.25],                            // Variation within Postures
      ["Change between Postures", "$entropy%", entropyScore*1.25],       // Entropy
      ["Total Score (/10)", "_", rating*1.25],                                                         // Total
    ];
    print(table);
    return table;
  }

  List<List<dynamic>> getColorProportions(){
    List<List<dynamic>> colorProps = [];

    for (var row in posCounts){
      switch(row[1]){
        case("straight"):{
          colorProps.add(["straight", Colors.green, row[0]]);
        }
        case("relaxed"):{
          colorProps.add(["relaxed", Colors.yellow, row[0]]);
        }
        case("forward_lean" || "forward_hunch"):{
          colorProps.add(["forward", Colors.red, row[0]]);
        }
        case("backward_lean" || "backward_slouch"):{
          colorProps.add(["backward", Colors.blue, row[0]]);
        }
        case("right_side_lean" || "right_side_slouch" || "left_side_lean" || "left_side_slouch"):{
          colorProps.add(["side", Colors.purple, row[0]]);
        }
      }
    }

    return colorProps;
  }

  List<dynamic> getStretches(){
    Map<String, dynamic> stretches = {
      'straight': 
      [['Shoulder Rolls', 'https://youtube.com/shorts/A7kgx8gGmPA?si=36VoEXwWXc-BCL-1'],
      ['Seated Neck Rotations', 'https://www.youtube.com/shorts/BPQIGjY6DA0'],
      ['Standing Shoulder Blade Squeezes', 'https://youtube.com/shorts/y-UpePzGSuI?si=Yx1w9GDX81PCjUyd']],

      'relaxed': 
      [['Seated Chest Opener', 'https://www.youtube.com/shorts/ki-pXqo5jkU'],
      ['Deep Breathing with Arm Movements', 'https://www.youtube.com/shorts/MrO1ZdDl9xg'],
      ['Seated Shoulder Shrugs', 'https://www.youtube.com/shorts/9t_Mcd7fPLE']],

      'forward_lean':
      [['Standing Hip Flexor Stretch', 'https://www.youtube.com/watch?v=ljCDEb_MIto'],
      ['Standing Back Extension', 'https://www.youtube.com/shorts/6lk2gQVFAGw'],
      ['Half-Kneeling Hip Flexor Stretch', 'https://www.youtube.com/watch?v=bnVfloe6yTo']],

      'forward_hunch':
      [['Doorway Chest Stretch', 'https://www.youtube.com/watch?v=Dmm8_S23I74'],
      ['Chin Tucks', 'https://www.youtube.com/shorts/-wrUruAXpbA'],
      ['Wall Angels','https://www.youtube.com/shorts/y2ZUHmx-IFY']],

      'backward_lean':
      [["Child's Pose", 'https://www.youtube.com/watch?v=kH12QrSGedM'],
      ['Posterior Pelvic Tilt', 'https://www.youtube.com/shorts/6Ayl6IXpgyM'],
      ['Supine Knees-to-Chest Stretch', 'https://www.youtube.com/watch?v=LugNxxfIdvo']],

      'backward_slouch':
      [['Seated Pelvic Tilts', 'https://www.youtube.com/shorts/I4kdOS4zrXE'],
      ['Seated Thoracic Extension', 'https://www.youtube.com/shorts/VH16GqIiy7Q'],
      ['Cat-Cow Stretch', 'https://www.youtube.com/shorts/aaTtWK7iLes']],

      'right_side_lean':
      [['Right Side Body Stretch', 'https://www.youtube.com/shorts/H5bjGU7hUeA'],
      ['Seated Side Bend', 'https://www.youtube.com/shorts/RTZf-pIlaWg?si=Ee1_BN2eqcVKJmc8'],
      ['Standing Overhead Side Reach', 'https://www.youtube.com/watch?v=_JGWt2BDCl4']],

      'right_side_slouch':
      [['Right Quadratus Lumborum Stretch', 'https://www.youtube.com/shorts/Vr5qKv9L8RU'],
      ['Right Upper Trapezius Stretch', 'https://www.youtube.com/shorts/BJG0Y7w5xbA'],
      ['Seated Trunk Rotation', 'https://www.youtube.com/shorts/ob-2L-uSqUc']],

      'left_side_lean':
      [['Side Body Stretch', 'https://www.youtube.com/shorts/Vko-SJok-fk'],
      ['Seated Side Bend', 'https://www.youtube.com/shorts/aJvfeuu71gw'],
      ['Standing Overhead Side Reach', 'https://www.youtube.com/watch?v=_JGWt2BDCl4']],

      'left_side_slouch':
      [['Left Quadratus Lumborum Stretch', 'https://www.youtube.com/shorts/ueLJkLKseKE'],
      ['Left Upper Trapezius Stretch', 'https://www.youtube.com/shorts/BJG0Y7w5xbA'],
      ['Open-Book Thoracic Rotation', 'https://www.youtube.com/watch?v=YMswmjk7Qj4']]
    };

    var pos1 = posCounts[mostSignificant][1];
    var pos2 = posCounts[secondMostSignificant][1];

    var stretchChoices = [stretches[pos1][0], stretches[pos1][1], stretches[pos2][2]];

    return stretchChoices;
  }

}