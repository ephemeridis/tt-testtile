<!---
This file is used to generate the project datasheet. Images live in docs/assets/.
Keep this file ASCII.
-->

## How it works

### Overview

This tile is a test vehicle for a small library of analog building blocks on GF180MCU. It contains three voltage references based on different physical mechanisms, a read-out path that digitises them on chip, an active-inductor LC oscillator and a capacitance multiplier. Each block is self-contained and can be exercised independently, so that a failure in one experiment does not obscure the results of the others. Every quantity of interest can be observed through the digital pins alone; the analog pins provide an independent path for calibration and direct observation.

![floorplan](assets/refgap_floorplan.png)

| Block | Principle | Primary observable |
|---|---|---|
| Bandgap reference | Op-amp-free BJT bandgap (PTAT current through a 1:8 PNP pair, added to a VBE) | Reference voltage |
| Chopped bandgap | Identical core with digitally controlled swapping of its matched pairs | Reference voltage in two chop states |
| ZTC reference | MOSFET biased at its zero-temperature-coefficient point | Reference voltage |
| Read-out | Comparator against an on-chip PWM digital-to-analog converter | Comparator decision |
| Active-inductor oscillator | Gyrator-C inductor with a MOS-capacitor tank and tunable negative resistance | Divided oscillation frequency |
| Capacitance multiplier | Current-mode multiplier compared against a plain capacitor | Ratio of two oscillator frequencies |
| Charge pump | Cross-coupled voltage doubler with a resistive divider tap | Divided output voltage through the read-out |

![blocks](assets/refgap_blocks.png)

### Voltage references

The three references were chosen to span distinct mechanisms, so that their relative behaviour over supply, temperature and time can be compared on the same die.

The plain bandgap omits the conventional operational amplifier. A matched NMOS pair forces equal currents in the two PNP branches instead, which reduces area and removes a stability concern, at the cost of sensitivity to mismatch in that pair. The chopped bandgap addresses this limitation. Its NMOS pair and PMOS mirror can be exchanged by a digital control, so that the mismatch-induced error changes sign between the two states. The mean of the two readings cancels the error to first order. The ZTC reference contains no bipolar devices. It is the simplest and smallest of the three, but its absolute value depends strongly on process, and it is expected to be the most susceptible to ageing.

### Read-out

![signal flow](assets/refgap_signal_flow.png)

One input is selected and compared with the output of an on-chip digital-to-analog converter. The converter low-pass filters a PWM or delta-sigma bitstream supplied by the host, so that its output is the duty cycle multiplied by the supply voltage. A successive-approximation search on the duty cycle therefore yields the input as a fraction of the supply, which makes the measurement ratiometric. A crossbar exchanges the comparator inputs on command. The comparator offset changes sign with the exchange and is removed by averaging the two thresholds. With the analog pins, an external voltage can be read through the same path to calibrate it, and the selected input can be observed directly on a pin.

### Active-inductor oscillator

A gyrator built from two transconductors and a capacitor emulates an inductor without a spiral. It resonates with a MOS-capacitor tank, and a cross-coupled pair supplies a programmable negative resistance. The lowest negative-resistance setting at which oscillation starts is a direct measure of tank loss, and therefore of the quality factor of the active inductor. The inductance is tuned coarsely by digital codes and continuously by an external bias current. A differential buffer converts the tank swing to logic levels, and an on-chip ripple counter divides the result to frequencies that the host can count.

### Capacitance multiplier

Two nominally identical relaxation oscillators are implemented. One charges a plain MOS capacitor; the other charges the same capacitor through a current-mirror multiplier. The ratio of their frequencies is the effective multiplication factor and is independent, to first order, of the absolute capacitance and charging current. Mismatch in the mirror affects the charge and discharge phases differently. A correction based on the measured duty cycle removes most of this error, so high and low times should be recorded rather than edge counts alone.

### Charge pump

A two-phase cross-coupled doubler raises the 3.3 V supply towards twice its value, clocked by the host. A high-value resistive divider samples the output, and a two-way switch routes either this sample or the ZTC reference to the third read-out channel, so the pumped voltage is measured with the same ratiometric method as the references. The output switches are PMOS devices whose well follows the pumped node. Simulation predicts brief forward bias of their source junctions at clock start and stop, and at low clock rates. The block is therefore intended to characterise both the attainable voltage and this behaviour, and it is idle unless clocked.

### Predicted characteristics

All values are from simulation (ngspice, gf180mcuD models) and are not yet confirmed in silicon. "Post-layout" denotes extracted devices with parasitic capacitance; "RC" adds extracted wire, diffusion and well resistance; "MC" denotes device mismatch at the typical corner and 27 C, with N samples. Values apply to the fabricated revision, which lacks the supply straps described under Known limitations.

| Quantity | Typical | Spread | Source |
|---|---|---|---|
| Bandgap output | 1.2017 V | 1.200 to 1.205 V over corners and -40 to 125 C | Post-layout |
| Bandgap temperature coefficient | 8.5 ppm/K | 7.9 to 18.4 ppm/K over corners | Post-layout |
| Bandgap mismatch | | sigma 3.0 mV | MC, N = 1000 |
| Chopped bandgap mismatch, average of both states | | sigma 0.60 mV | MC, N = 1000 |
| ZTC output | 1.2264 V | 1.101 to 1.359 V over corners | Post-layout |
| ZTC temperature coefficient | 14.3 ppm/K | | Post-layout |
| ZTC mismatch | | sigma 1.85 mV | MC, N = 1000 |
| Comparator offset, single reading | 0 | sigma 1.65 mV | MC, N = 500 |
| Comparator offset, swap-averaged | 11 uV | | MC, N = 500 |
| Comparator systematic error, rising DAC (not removed by swap) | 1 to 4 mV late | | RC |
| DAC settling after a 10 % duty step, to 1 mV | 65 us | | Schematic |
| DAC ripple at 5 MHz PWM | 0.15 mV p-p | | Schematic |
| Reference start-up after VDD reaches 3.3 V, to 1 mV | 1.3 us | | Extracted |
| Oscillator frequency, lowest to highest inductance code | 86 to 164 MHz | | RC |
| Oscillator frequency, 0 to 50 uA bias current | +40 to +46 MHz | | Post-layout |
| Capacitance multiplication factor, duty-corrected | 9.5 | sigma 6.6 % | Post-layout, MC N = 297 |
| Capacitance multiplier, multiplied side | does not oscillate | all corners | RC |
| Charge pump output, unloaded except for its divider | 4.6 V | 3.6 to 5.7 V depending on clock rate and corner | Schematic and post-layout |

## How to test

### Preparation

| Step | Purpose |
|---|---|
| Measure the chip supply with a multimeter | Absolute scale for every ratiometric reading |
| Hold reset low while measuring references | Disables the capacitance multiplier, which otherwise toggles continuously |
| Keep all unused inputs low | Defined state for every block |
| Disconnect any pull-down on ua[1] | The observation pin has a high source impedance; a 10 MOhm load reads about 12 mV low |

### Control summary

| Experiment | Controls | Observed on |
|---|---|---|
| Select a reference | ui[0] bandgap, ui[1] chopped bandgap, ui[2] ZTC (exactly one high) | uo[0] |
| Select the external input | ui[5], with the voltage applied to ua[0] | uo[0] |
| DAC input | ui[7], PWM or delta-sigma bitstream | |
| Comparator input swap | ui[3] | uo[0] (sense inverted) |
| Chop state | ui[4] | |
| Direct observation of the selected input | ui[6] | ua[1] |
| Oscillator enable, inductance code, negative-resistance code | uio[0], uio[2:1], uio[5:3] | uo[1] (f/16), uo[2] (f/256) |
| Oscillator bias current | current into ua[2] | |
| Capacitance multiplier | enabled while rst_n is high | uo[3] plain, uo[4] multiplied |
| Charge pump clock | uio[6] | |
| Read-out channel 2 source (ZTC or pump divider) | uio[7] | uo[0] with ui[2] selected |

### Procedure

1. **References.** Keep the oscillator, multiplier and pump idle. Drive the DAC input with a PWM or delta-sigma bitstream of at least 5 MHz. Select one source and perform a successive-approximation search on the duty cycle, allowing the DAC to settle before each comparison (see the timing table). Approach the threshold from above (falling DAC), since rising trips are late by 1 to 4 mV, and take a majority vote near the threshold, where the output may chatter. Repeat with the comparator inputs swapped and average the two thresholds. The input voltage is the averaged duty cycle multiplied by the measured supply. For the best absolute accuracy, observe the reference directly on ua[1] with a 1 GOhm meter.
2. **Chopped bandgap.** Measure in both chop states and average. The difference between the states is itself a measurement of the mismatch in the core.
3. **Noise and relative stability.** Interleave repeated readings of the three references. The pairwise differences allow the noise of each reference to be separated (three-cornered hat).
4. **Calibration.** Apply known voltages from a source below 1 kOhm to the external input and read them through the same path, using the same search direction, to determine the gain, offset and linearity of the read-out. This calibration also absorbs the systematic comparator error.
5. **Oscillator.** Leave the bias pin unconnected initially. For each inductance code, increase the negative-resistance code from zero until the divided output toggles, and record the frequency at each code. Then apply the bias current in small increments.
6. **Capacitance multiplier.** Record period and duty cycle of both outputs and compute the duty-corrected ratio. If uo[4] is static, record this as the expected consequence of the missing supply straps.
7. **Charge pump.** Select the pump divider as the source of the third channel and read it as in step 1 while clocking the pump; the pumped voltage is five times the reading. Record the result against clock frequency, and measure the supply current with the pump running and idle.
8. **Interaction.** Repeat a reference reading with the oscillator enabled and disabled to quantify supply and substrate coupling.

### Timing and operating limits

| Parameter | Value |
|---|---|
| PWM frequency | 5 MHz or more |
| Wait after a duty change, small step | 40 us or more |
| Wait after a duty change, large step | 110 us or more |
| Wait after toggling the chop state | 5 us or more |
| Wait after toggling the observation switch | 10 us or more |
| Oscillator negative-resistance code for reliable output | 4 or more at the lowest inductance codes; as high as possible (5 to 7) at the highest inductance codes; 6 or more when cold |
| Oscillator bias current | 50 uA maximum at room temperature; start with the pin unconnected, as a few uA can stop oscillation when hot; never ground the pin |
| Charge pump clock | 5 to 20 MHz; keep low when not in use |
| Observation pin load | 1 GOhm or more; reads approximately 0.9 mV low per 10 nA of leakage |
| External input source impedance | below 1 kOhm |

### Known limitations

| Limitation | Consequence |
|---|---|
| PNP devices drawn with a layout generator rather than the PDK cell | Absolute bandgap voltage may deviate from the model |
| Some transistor sources reach VDD or VSS only through well or diffusion (170 to 840 Ohm); invisible to LVS, found after submission | Multiplied side of the capacitance multiplier is not expected to oscillate; oscillator 7 to 13 % slower; fixed in the repository, not in this silicon |
| Shared supply resistance at the read-out (15 to 20 Ohm) | Comparator decisions on a rising DAC are 1 to 4 mV late and may chatter; not cancelled by the swap |
| Resistor mismatch not modelled | Mismatch spread of the bandgaps may be underestimated |
| Oscillator buffer at high inductance codes and low negative-resistance codes | Tank may oscillate without a valid digital output, on many dies after layout parasitics; the lowest inductance code is the most reliable |
| Bias current at high temperature | Even a few microamperes can stop oscillation at slow, hot conditions |
| Capacitance multiplier mirror mismatch | With the straps, about 1 in 12 dies may still not oscillate on the multiplied side |

## External hardware

| Item | Use |
|---|---|
| Tiny Tapeout demo board | Generates the PWM bitstream, sets the controls and counts the oscillator outputs |
| Multimeter | Supply measurement |
| Precision voltage source (low impedance) | Calibration through the external input |
| High-impedance voltmeter (1 GOhm or more) | Direct observation of the selected input |
| Resistor or current source | Oscillator bias current |
