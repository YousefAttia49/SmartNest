/*
  SmartNest Lite - temperature sensor test
  Upload, open Serial Monitor at 9600 baud, wait 1 minute without touching the sensor.
  Wiring expected: 5V -> fixed resistor -> A0 -> NTC -> GND
*/
const int TEMP_PIN  = A0;
const int FAN_RELAY = 7;

const float R_FIXED = 220.0;    // change to 10000.0 after fitting a 10K resistor
const float R_NTC25 = 10000.0;
const float BETA    = 3950.0;

void setup() {
  digitalWrite(FAN_RELAY, HIGH);   // fan OFF (fan is on the relay's NC screw)
  pinMode(FAN_RELAY, OUTPUT);
  Serial.begin(9600);
}

void loop() {
  long sum = 0;
  for (int i = 0; i < 100; i++) { sum += analogRead(TEMP_PIN); delay(2); }
  float raw = sum / 100.0;

  Serial.print("RAW: "); Serial.print(raw, 1);
  if (raw < 1 || raw > 1022) {
    Serial.println("  -> check wiring (open or short circuit)");
  } else {
    float rNtc = R_FIXED * raw / (1023.0 - raw);
    float t = 1.0 / (log(rNtc / R_NTC25) / BETA + 1.0 / 298.15) - 273.15;
    Serial.print(" | NTC ohms: "); Serial.print(rNtc, 0);
    Serial.print(" | Temp: ");     Serial.print(t, 1);
    Serial.println(" C");
  }
  delay(800);
}
