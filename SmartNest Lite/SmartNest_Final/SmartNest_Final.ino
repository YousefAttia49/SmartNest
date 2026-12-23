/*
  SmartNest Lite - Smart Room Automation System (hardware version - home-made NTC)
  IoT in Mobile - Team Project
  Board: Arduino Uno   |   Simulator: Wokwi (wokwi.com)

  Features:
   1) Smart Light     : PIR motion sensor -> white LED
   2) Smart Fan       : Temperature > 30 C -> relay turns the fan ON
   3) Fire Alarm      : Temperature > 50 C -> red LED + buzzer
   4) Status Display  : 16x2 I2C LCD shows temperature and room status
*/

#include <Wire.h>
#include "LiquidCrystal_I2C.h"  // library files are next to this sketch

LiquidCrystal_I2C lcd(0x27, 16, 2);

// ---------- Pins ----------
const int PIR_PIN    = 2;   // PIR motion sensor (OUT)
const int FAN_RELAY  = 7;   // Relay module (IN) -> fan
const int BUZZER_PIN = 8;   // Buzzer
const int ALARM_LED  = 12;  // Red LED (fire alarm)
const int LIGHT_LED  = 13;  // White LED (room light)
const int TEMP_PIN   = A0;  // NTC temperature sensor (OUT)

// ---------- Thresholds ----------
const float FAN_TEMP  = 30.0;  // fan turns on above this
const float FIRE_TEMP = 50.0;  // fire alarm above this
const float BETA = 3950;       // NTC sensor beta coefficient

// Fan wire is on the relay's NC screw, so the relay logic is reversed:
// relay OFF -> fan ON,  relay ON -> fan OFF
const bool FAN_ON_LEVEL = LOW;

// ---------- Home-made NTC sensor ----------
// 5V -> fixed resistor -> A0 -> NTC thermistor (10K) -> GND
const float R_FIXED = 220.0;    // the fixed resistor we used (ohms)
const float R_NTC25 = 10000.0;  // thermistor resistance at 25 C
const float TEMP_OFFSET = 0.0;  // calibration: real room temperature minus displayed temperature

float readTemperature() {
  long sum = 0;
  for (int i = 0; i < 20; i++) { sum += analogRead(TEMP_PIN); delay(2); }
  float raw = sum / 20.0;                  // average of 20 readings
  if (raw < 1)    raw = 1;
  if (raw > 1022) raw = 1022;
  float rNtc = R_FIXED * raw / (1023.0 - raw);   // thermistor resistance
  return 1.0 / (log(rNtc / R_NTC25) / BETA + 1.0 / 298.15) - 273.15 + TEMP_OFFSET;
}

void printLine(int row, String text) {
  while (text.length() < 16) text += " ";   // pad to clear old characters
  lcd.setCursor(0, row);
  lcd.print(text);
}

void setup() {
  pinMode(PIR_PIN, INPUT);
  pinMode(FAN_RELAY, OUTPUT);
  digitalWrite(FAN_RELAY, !FAN_ON_LEVEL);   // fan OFF at start
  pinMode(BUZZER_PIN, OUTPUT);
  pinMode(ALARM_LED, OUTPUT);
  pinMode(LIGHT_LED, OUTPUT);

  Serial.begin(9600);
  lcd.init();
  lcd.backlight();
  printLine(0, " SmartNest Lite");
  printLine(1, "  Starting...");
  delay(1500);
}

void loop() {
  float temp  = readTemperature();
  bool motion = digitalRead(PIR_PIN) == HIGH;
  bool fanOn  = temp > FAN_TEMP;
  bool fire   = temp > FIRE_TEMP;

  // 1) Smart Light
  digitalWrite(LIGHT_LED, motion ? HIGH : LOW);

  // 2) Smart Fan
  digitalWrite(FAN_RELAY, fanOn ? FAN_ON_LEVEL : !FAN_ON_LEVEL);

  // 3) Fire Alarm
  digitalWrite(ALARM_LED, fire ? HIGH : LOW);
  if (fire) tone(BUZZER_PIN, 1000);
  else      noTone(BUZZER_PIN);

  // 4) Status Display
  printLine(0, "T:" + String(temp, 1) + "C " + (fanOn ? "Fan:ON" : "Fan:OFF"));
  if (fire)        printLine(1, "!! FIRE ALERT !!");
  else if (motion) printLine(1, "Light:ON  Person");
  else             printLine(1, "Light:OFF Empty");

  Serial.print("Temp: ");    Serial.print(temp, 1);
  Serial.print(" C | Motion: "); Serial.print(motion ? "YES" : "NO");
  Serial.print(" | Fan: ");  Serial.print(fanOn ? "ON" : "OFF");
  Serial.print(" | Fire: "); Serial.println(fire ? "ALERT" : "OK");

  delay(300);
}
