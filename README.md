# Mixed Signal Receiver Project

## What This Is
This project is a mixed signal receiver that processes analog signals using an FPGA DSP chain and a Python model to verify the results.

The system takes analog input signals, samples them with an ADC, runs them through filters in the FPGA, and then compares the output to a software model.

## What I Built
- FPGA DSP chain with DC blocking and moving average filtering
- Microcontroller code to collect ADC data
- Python model used to plot and analyze DSP data
- Input signals including sine waves, step inputs, pulse trains, and AM signals

## How The Signal Is Processed
1. Analog signal is sampled by ADC  
2. Signal is centered  
3. DC blocking filter removes offset  
4. Moving average filter smooths the signal  
5. Output is plotted and compared to the model  

## Tools Used
- Python
- Verilog / Vivado
- Arduino
- NumPy and Matplotlib

## Author
Gavin Silaika  
Electrical Engineering Student at RPI