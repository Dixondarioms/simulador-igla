// Facsimil del lanzador: ESP32 + BNO055 + controles.
//
// Manda por USB serial (115200 baudios) una linea JSON por mensaje:
//   {"q":[w,x,y,z]}                                   ~100 Hz, orientacion
//   {"b":{"tapa":1,"bcu":0,"iff":0,"g1":0,"g2":0,"modo":0}}
//                                                     al cambiar y cada 250 ms
//   {"cal":[sis,giro,acel,mag]}                       cada 1 s (0..3)
// Recibe lineas {"tono":1,"luz":1,"vib":0} para el zumbador, el LED de
// captura y el vibrador.
//
// Montaje: el eje X del BNO055 a lo largo del tubo, hacia la boca, con la
// placa "boca arriba". Si se monta de otra forma, cambiar imu.eje_tubo en
// parametros.json (no hace falta tocar este programa).
//
// Bibliotecas: "Adafruit BNO055" y "Adafruit Unified Sensor" (Gestor de
// bibliotecas del IDE de Arduino). Placa: ESP32 Dev Module.

#include <Wire.h>
#include <Adafruit_Sensor.h>
#include <Adafruit_BNO055.h>

// Controles: a masa al accionarse (INPUT_PULLUP).
const int PIN_TAPA = 25;   // interruptor: cerrado = tapa retirada
const int PIN_BCU  = 26;   // fuente de alimentacion (pulsador o interruptor)
const int PIN_IFF  = 27;   // boton del interrogador
const int PIN_G1   = 32;   // gatillo, primera etapa
const int PIN_G2   = 33;   // gatillo, segunda etapa (a fondo)
const int PIN_MODO = 14;   // selector: cerrado = encuentro
// Salidas.
const int PIN_ZUMBADOR = 18;
const int PIN_LED      = 19;
const int PIN_VIBRADOR = 23;

// En interiores, cerca del proyector y de estructuras metalicas, el
// magnetometro se desvia: IMUPLUS (sin brujula) es mas estable, y la
// deriva lenta del rumbo se corrige con "recentrar" (tecla X).
#define MODO_BNO OPERATION_MODE_IMUPLUS

const int PINES[] = {PIN_TAPA, PIN_BCU, PIN_IFF, PIN_G1, PIN_G2, PIN_MODO};
const char* NOMBRES[] = {"tapa", "bcu", "iff", "g1", "g2", "modo"};
const int N = 6;

Adafruit_BNO055 bno(55, 0x28, &Wire);
bool imu_ok = false;

bool estado[N];
bool crudo[N];
unsigned long cambio[N];
unsigned long t_imu = 0, t_botones = 0, t_cal = 0;
String entrada;

bool leer(int i) { return digitalRead(PINES[i]) == LOW; }

void enviar_botones() {
  Serial.print("{\"b\":{");
  for (int i = 0; i < N; i++) {
    Serial.print("\"");
    Serial.print(NOMBRES[i]);
    Serial.print("\":");
    Serial.print(estado[i] ? 1 : 0);
    if (i < N - 1) Serial.print(",");
  }
  Serial.println("}}");
}

void aplicar_retorno(const String& s) {
  bool tono = s.indexOf("\"tono\":1") >= 0;
  bool luz = s.indexOf("\"luz\":1") >= 0;
  bool vib = s.indexOf("\"vib\":1") >= 0;
  if (tono) tone(PIN_ZUMBADOR, luz ? 1250 : 700);
  else noTone(PIN_ZUMBADOR);
  digitalWrite(PIN_LED, luz ? HIGH : LOW);
  digitalWrite(PIN_VIBRADOR, vib ? HIGH : LOW);
}

void setup() {
  Serial.begin(115200);
  for (int i = 0; i < N; i++) {
    pinMode(PINES[i], INPUT_PULLUP);
    estado[i] = crudo[i] = leer(i);
    cambio[i] = 0;
  }
  pinMode(PIN_LED, OUTPUT);
  pinMode(PIN_VIBRADOR, OUTPUT);
  Wire.begin();
  imu_ok = bno.begin(MODO_BNO);
  if (imu_ok) {
    delay(100);
    bno.setExtCrystalUse(true);
  } else {
    Serial.println("{\"error\":\"no se encontro el BNO055\"}");
  }
}

void loop() {
  unsigned long ahora = millis();

  // Botones con antirrebote de 15 ms.
  bool hubo_cambio = false;
  for (int i = 0; i < N; i++) {
    bool v = leer(i);
    if (v != crudo[i]) {
      crudo[i] = v;
      cambio[i] = ahora;
    }
    if (crudo[i] != estado[i] && ahora - cambio[i] >= 15) {
      estado[i] = crudo[i];
      hubo_cambio = true;
    }
  }
  if (hubo_cambio || ahora - t_botones >= 250) {
    t_botones = ahora;
    enviar_botones();
  }

  // Orientacion a 100 Hz.
  if (imu_ok && ahora - t_imu >= 10) {
    t_imu = ahora;
    imu::Quaternion q = bno.getQuat();
    Serial.print("{\"q\":[");
    Serial.print(q.w(), 5); Serial.print(",");
    Serial.print(q.x(), 5); Serial.print(",");
    Serial.print(q.y(), 5); Serial.print(",");
    Serial.print(q.z(), 5);
    Serial.println("]}");
  }

  // Estado de la calibracion interna del BNO, una vez por segundo.
  if (imu_ok && ahora - t_cal >= 1000) {
    t_cal = ahora;
    uint8_t s, g, a, m;
    bno.getCalibration(&s, &g, &a, &m);
    Serial.printf("{\"cal\":[%d,%d,%d,%d]}\n", s, g, a, m);
  }

  // Ordenes desde el simulador.
  while (Serial.available()) {
    char c = Serial.read();
    if (c == '\n') {
      aplicar_retorno(entrada);
      entrada = "";
    } else if (entrada.length() < 120) {
      entrada += c;
    }
  }
}
