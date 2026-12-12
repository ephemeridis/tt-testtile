![](../../workflows/gds/badge.svg) ![](../../workflows/docs/badge.svg) ![](../../workflows/test/badge.svg) ![](../../workflows/fpga/badge.svg)

# analog components testtile

disclaimer: various factors conspired to result in this project being started, I think, _six hours_ (give or take) from the deadline for the TTGF26G shuttle, due in part to me only receiving the coupon codes from a workshop a day before the deadline (thats fun!). This project makes _liberal_ use of our my _good friend_ (its Claude). Yes, this project is done with Claude Code, and admittedly I myself have mixed feelings about it...

_on that note_, we cringe on.

## what is this?

This is a tile which includes a selection of **common analog components** as modular units, with the goal of _testing and validating them_, and _characterizing their performance_ (assuming they work). This is in hopes that these units can be used **confidently in future designs** on GF180 (well, as much confidence as an analog design can have, I suppose). And maybe it can provide useful silicon data for GF180 as well.

## what is in it?

In the tile, I have opted to include 3 types of **on-chip voltage references**, which can be read out via an **on-chip ADC** (see bonus content) or an **analog pin**, an **active-inductor LC oscillator**, an **active capacitor** (capacitance multiplier), and a last-minute **charge pump** (more on that below).

![floorplan](docs/assets/refgap_floorplan.png)

| unit                                   | what it is                                                   | why though                                                   |
| -------------------------------------- | ------------------------------------------------------------ | ------------------------------------------------------------ |
| bandgap voltage reference              | Op-amp-less (poor-man's) BJT bandgap voltage reference       | small simple way to get a _somewhat_ temperature stable voltage from BJTs with an NMOS pair substituting for the op-amp |
| chopped bandgap voltage reference      | Less shitty (hopefully) op-amp-less bandgap reference using digital chopper compensation | no op-amp is not great since the mismatch betweeen the BJT currents (due to the NMOS pair substituting for the op-amp) will reduce the stability, so this is a digital compensation method to reclaim some accuracy |
| ZTC voltage reference                  | Classic                                                      | no BJTs, even simpler CMOS voltage reference. takes the least space but not process-independent, and susceptible to aging |
| active-inductor LC oscillator          | gyrator-C inductor (not a spiral inductor)                   | useful for RF circuits where you dont want to fill your entire design with spiral runes. can also be tuned! |
| capacitance multliper/active capacitor | current-mode capacitance multiplier                          | again useful for RF circuits where the capacitance required will occupy too much physical space |
| charge pump                            | cross-coupled voltage doubler, read out through the ADC via a divider | getting more than 3.3 V out of a 3.3 V tile (~5.7 V, hopefully) without an external supply. handy for things like eFuses, and _measuring_ how high it actually goes is half the point |

and here is what it actually looks like in silicon (the GDS that went to the fab):

![layout](docs/assets/refgap_layout.png)

Honestly, until the tile comes back there is a good chance that these may not function. But on the off chance that they do, I hope this will serve as useful components, or at least useful data, to future designs (especially ambitious RF designs!).

### bonus content

I initially wanted to not use any analog pins, so I opted for a digital readout with an okay-ish ADC. so there is a ratiometric ADC made out of a comparator and a PWM allowing for digital readout of the voltage. The PWM/delta-sigma DAC serves as an input for one leg of the comparator so the digital readout knows the analog voltage in comparison to the DAC. 

![signal flow](docs/assets/refgap_signal_flow.png)

Naturally this is not very good for ...ahem... _metrology_ purposes since we do not know how accurate it is. So now, with the analog pins, the DAC and the ADC can both be characterised!

### under the hood

schematics (redrawn from the actual netlists, real device sizes) and layouts (every device boxed by role) for each block.

<details><summary>bandgap</summary>

![bandgap schematic](docs/assets/refgap_sch_bgcore.png)
![bandgap layout](docs/assets/refgap_lay_bgcore.png)
</details>

<details><summary>chopped bandgap</summary>

![chopped bandgap schematic](docs/assets/refgap_sch_bgchop.png)
![chopped bandgap layout](docs/assets/refgap_lay_bgchop.png)
</details>

<details><summary>ZTC reference</summary>

the circuit parks one transistor where its current-voltage curves at different temperatures cross using a resistor load line. actually, it sits a little to the left of the crossing on purpose so the resistor's own drift cancels out:

![ZTC load line](docs/assets/refgap_ztc_loadline.png)
![ZTC schematic](docs/assets/refgap_sch_ztccore.png)
![ZTC layout](docs/assets/refgap_lay_ztccore.png)
</details>

<details><summary>read-out</summary>

![read-out schematic](docs/assets/refgap_sch_readout.png)
![read-out layout](docs/assets/refgap_lay_readout.png)
</details>

<details><summary>active-inductor oscillator</summary>

![oscillator schematic](docs/assets/refgap_sch_aiosc.png)
![oscillator layout](docs/assets/refgap_lay_aiosc.png)
</details>

<details><summary>capacitance multiplier</summary>

![capacitance multiplier schematic](docs/assets/refgap_sch_capm.png)
![capacitance multiplier layout](docs/assets/refgap_lay_capm.png)
</details>

<details><summary>charge pump</summary>
![charge pump schematic](docs/assets/refgap_sch_cpump.png)
![charge pump layout](docs/assets/refgap_lay_cpump.png)
</details>

## why is it?

Well, I finished the Tiny Tapeout workshop and I was wracking my brain for what to do. I realised that I want to tapeout something which would _actually benefit_ from being made in silicon. This ruled out most of the RTL/digital projects, as well, most of those I could prototype with an FPGA. So the decision came naturally to analog.

I know that analog circuitry is fickle and the actual physical characteristics of the layout matter, especially for RF components, and I wanted to validate **useful functional units** for possible future designs on this process.

If it doesn't work, well, that is a datapoint too.

## testing

see docs/info.md for pinout and the measurement procedure!

## why it may not work

A lot of reasons, honestly. something something, theory can only take you so far, something.

- the models are assumed to be accurate, but the BJTs were drawn with a layout generator instead of the characterised PDK cell, so the bandgap voltages may be off (but hopefully not _broken_)
- resistor mismatch is not in the models, and most of the mismatch (Monte Carlo) runs were at the typical corner only
- **found after submission:** some transistors in the read-out, oscillator, pump and capacitance multiplier only reach VDD/VSS _through the well/diffusion of their guard rings_ (100 to 840 Ohm) instead of metal. LVS can't see this (it treats diffusion as a wire), only an RC extraction does. The references are fine, but the multiplied side of the capacitance multiplier is predicted to be dead in this silicon. a metal-strap fix is on main, but it missed the shuttle.

![rail resistance](docs/assets/refgap_rails.png)

![lumped vs silicon](docs/assets/refgap_lvs_capm.png)
- latch-up, substrate coupling, and the metal fill added after the checks are all invisible to the simulator
- the oscillator and capacitance multiplier live on small signal swings and good matching, so they are the most likely to misbehave. the oscillator buffer went through three versions in one night to get there (v4 now works at the settings where v3 did not)
- the **charge pump** is the spiciest one. its output transistors briefly forward-bias their own well when the pump starts and stops. the analysis says it is _probably_ fine (tiny charge, guard rings, nanoseconds), but it is a shared chip, so like, _try at your own risk I guess_?
- and, _yes_, the whole thing was designed in a single night. Having Claude in the loop is what made the verification possible in that time (thousands of Monte Carlo runs, corner sweeps, stress tests, DRC/LVS, an independent netlist review), so do with that what you will.
