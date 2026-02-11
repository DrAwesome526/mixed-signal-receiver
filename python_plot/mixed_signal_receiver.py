import numpy as np
import matplotlib.pyplot as plt
from pathlib import Path

DATA_DIR = Path(r"C:\Users\silai\OneDrive\Desktop\dsp_txt_data_updated")

FILES = [
    "01_slow_sine_5hz.txt",
    "02_fast_sine_120hz.txt",
    "03_step_input.txt",
    "04_pulse_train.txt",
    "05_am_sine.txt",
]

TITLES = [
    "5 Hz Sine (0–5 V)",
    "120 Hz Sine (0–5 V)",
    "Step Input (0→5 V)",
    "Pulse Train",
    "AM Sine (Carrier + Envelope)",
]

FS = 2000.0                
DT = 1.0 / FS

ADC_BITS = 10
ADC_MAX = 1023
VREF = 5.0

A = 0.995                   
MA_LEN = 16                 


PLOT_WINDOW_SEC = [
    None,     # 5 Hz
    0.10,     # 120 Hz -> show first 0.10s (~12 cycles)
    None,     # step
    None,     # pulse train
    None,     # AM
]

def fpga_dsp(adc_counts):
    x_prev = 0.0
    y_prev = 0.0

    hist = np.zeros(MA_LEN)
    idx = 0
    sum_ma = 0.0

    out = np.zeros(len(adc_counts))

    for n, adc in enumerate(adc_counts):
        # Center ADC
        x = adc - 512

        # DC blocker
        y = x - x_prev + A * y_prev
        x_prev = x
        y_prev = y

        # Moving average
        sum_ma -= hist[idx]
        hist[idx] = y
        sum_ma += y
        idx = (idx + 1) % MA_LEN

        # Re-center + clamp
        y_out = sum_ma / MA_LEN + 512
        out[n] = np.clip(y_out, 0, ADC_MAX)

    return out

# -----------------------------
# LOAD DATA FILES
# -----------------------------
signals_adc = []
for fname in FILES:
    path = DATA_DIR / fname
    adc = np.loadtxt(path)
    signals_adc.append(adc)

# -----------------------------
# PLOT
# -----------------------------
fig, axes = plt.subplots(len(FILES), 2, figsize=(14, 12), sharex=False)
fig.suptitle("Mixed-Signal Receiver: Input vs FPGA DSP Output", fontsize=16)

for i, adc in enumerate(signals_adc):
    t = np.arange(len(adc)) * DT

    # Convert ADC → volts
    vin = adc * (VREF / ADC_MAX)

    # DSP output
    dsp = fpga_dsp(adc)

    # Apply per-signal window (zoom)
    win = PLOT_WINDOW_SEC[i]
    if win is not None:
        mask = t <= win
        t_plot = t[mask]
        vin_plot = vin[mask]
        dsp_plot = dsp[mask]
    else:
        t_plot = t
        vin_plot = vin
        dsp_plot = dsp

    # Input plot
    axes[i, 0].plot(t_plot, vin_plot, linewidth=1.5)
    axes[i, 0].set_ylabel("Voltage (V)")
    axes[i, 0].set_title(f"{TITLES[i]} — Analog Input")
    axes[i, 0].grid(True)

    # DSP plot
    axes[i, 1].plot(t_plot, dsp_plot, linewidth=1.5)
    axes[i, 1].set_ylabel("ADC Counts")
    axes[i, 1].set_title("FPGA DSP Output")
    axes[i, 1].grid(True)

    # Nice x-limits when zoomed
    if win is not None:
        axes[i, 0].set_xlim(0, win)
        axes[i, 1].set_xlim(0, win)

axes[-1, 0].set_xlabel("Time (seconds)")
axes[-1, 1].set_xlabel("Time (seconds)")

plt.tight_layout(rect=[0, 0, 1, 0.97])
plt.show()
