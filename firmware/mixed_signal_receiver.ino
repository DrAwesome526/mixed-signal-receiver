#include <SPI.h>
#include <SoftwareSerial.h>

// ---------- USER SETTINGS ----------
const int PIN_ADC = A0;

// Sample rate: start conservative while bring-up happens.
// You can raise later (2000 -> 5000) once everything is stable.
const unsigned long FS_HZ = 2000;
const unsigned long TS_US = 1000000UL / FS_HZ;

// Hardware Serial -> USB-TTL -> PC
const unsigned long PC_BAUD = 115200;

// FPGA return UART (FPGA TX -> Arduino pin 8)
const unsigned long FPGA_BAUD = 115200;

// SoftwareSerial pins for FPGA UART
// FPGA TX -> Arduino 8 (RX)
// Arduino 9 (TX) optional back to FPGA (level shift if used)
const uint8_t FPGA_UART_RX_PIN = 8;
const uint8_t FPGA_UART_TX_PIN = 9;

// SPI SS pin (Uno)
const uint8_t SPI_SS_PIN = 10;

// Framing bytes
const uint8_t SPI_SYNC = 0xA5;   // Arduino -> FPGA
const uint8_t UART_SYNC = 0x5A;  // FPGA -> Arduino

// Output format to PC: CSV that Python can graph easily.
// Columns: t_us, raw_counts, dsp_counts
// (All integers, one line per sample)
#define OUTPUT_CSV 1
// -----------------------------------

SoftwareSerial fpgaSerial(FPGA_UART_RX_PIN, FPGA_UART_TX_PIN);

unsigned long t_next_us;

// UART parse state for FPGA -> Arduino
enum RxState { WAIT_SYNC, GET_LSB, GET_MSB };
RxState rxState = WAIT_SYNC;
uint8_t rx_lsb = 0;
uint16_t dsp_counts = 0;
bool dsp_valid = false;

static inline void fpga_uart_poll() {
  while (fpgaSerial.available()) {
    uint8_t b = (uint8_t)fpgaSerial.read();

    switch (rxState) {
      case WAIT_SYNC:
        if (b == UART_SYNC) rxState = GET_LSB;
        break;

      case GET_LSB:
        rx_lsb = b;
        rxState = GET_MSB;
        break;

      case GET_MSB:
        dsp_counts = ((uint16_t)b << 8) | rx_lsb;
        dsp_valid = true;
        rxState = WAIT_SYNC;
        break;
    }
  }
}

static inline void spi_send_sample(uint16_t counts) {
  // Send: A5, LSB, MSB (10-bit sample carried in 16 bits)
  digitalWrite(SPI_SS_PIN, LOW);
  SPI.transfer(SPI_SYNC);
  SPI.transfer((uint8_t)(counts & 0xFF));
  SPI.transfer((uint8_t)((counts >> 8) & 0xFF));
  digitalWrite(SPI_SS_PIN, HIGH);
}

void setup() {
  // PC output over USB-TTL (Arduino HW UART)
  Serial.begin(PC_BAUD);

  // SPI setup
  SPI.begin();
  pinMode(SPI_SS_PIN, OUTPUT);
  digitalWrite(SPI_SS_PIN, HIGH);

  // Faster ADC (prescaler = 16). Faster reads, slightly more noise.
  ADCSRA = (ADCSRA & 0b11111000) | 0b00000100;

  // FPGA return UART
  fpgaSerial.begin(FPGA_BAUD);

  t_next_us = micros();

  // Header (helps Python)
#if OUTPUT_CSV
  Serial.println("t_us,raw_counts,dsp_counts");
#endif
}

void loop() {
  // Keep polling FPGA UART so we don't overflow its buffer
  fpga_uart_poll();

  // Fixed-rate sampling
  while ((long)(micros() - t_next_us) < 0) {}
  unsigned long t_us = t_next_us;
  t_next_us += TS_US;

  // Sample ADC
  uint16_t raw_counts = (uint16_t)analogRead(PIN_ADC); // 0..1023

  // Send to FPGA via SPI
  spi_send_sample(raw_counts);

  // Poll again right after sending (often FPGA responds quickly)
  fpga_uart_poll();

  // If no DSP sample yet, output last known or mark as -1
  int out_dsp = dsp_valid ? (int)dsp_counts : -1;

#if OUTPUT_CSV
  Serial.print(t_us);
  Serial.print(",");
  Serial.print(raw_counts);
  Serial.print(",");
  Serial.println(out_dsp);
#else
  // Alternate: volts + dsp_counts (if you prefer)
  float volts = raw_counts * (5.0f / 1023.0f);
  Serial.print(volts, 4);
  Serial.print(",");
  Serial.println(out_dsp);
#endif

  dsp_valid = false; // consume it (expect 1 DSP output per input)
}
