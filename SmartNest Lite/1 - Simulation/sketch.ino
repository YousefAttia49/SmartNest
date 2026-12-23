/*
  SmartNest Lite - Smart Room Automation System
  IoT in Mobile - Team Project
  Board: Arduino Uno   |   Simulator: Wokwi (wokwi.com)

  Features:
   1) Smart Light     : PIR motion sensor -> white LED
   2) Smart Fan       : Temperature > 30 C -> relay turns the fan ON
   3) Fire Alarm      : Temperature > 50 C -> red LED + buzzer
   4) Status Display  : 16x2 I2C LCD shows temperature and room status
*/

#include <Wire.h>
#include <LiquidCrystal_I2C.h>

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

float readTemperature() {
  int raw = analogRead(TEMP_PIN);
  return 1 / (log(1 / (1023.0 / raw - 1)) / BETA + 1.0 / 298.15) - 273.15;
}

void printLine(int row, String text) {
  while (text.length() < 16) text += " ";   // pad to clear old characters
  lcd.setCursor(0, row);
  lcd.print(text);
}

void setup() {
  pinMode(PIR_PIN, INPUT);
  pinMode(FAN_RELAY, OUTPUT);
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
  digitalWrite(FAN_RELAY, fanOn ? HIGH : LOW);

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
