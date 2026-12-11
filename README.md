![](../../workflows/gds/badge.svg) ![](../../workflows/docs/badge.svg) ![](../../workflows/test/badge.svg) ![](../../workflows/fpga/badge.svg)

# analog components testtile

disclaimer: various factors conspired to result in this project being started, I think, _six hours_ (give or take) from the deadline for the TTGF26G shuttle, due in part to me only receiving the coupon codes from a workshop a day before the deadline (thats fun!). This project makes _liberal_ use of our my _good friend_ (its Claude). Yes, this project is done with Claude Code, and admittedly I myself have mixed feelings about it...

_on that note_, we cringe on.

## what is this?

This is a tile which includes a selection of **common analog components** as modular units, with the goal of _testing and validating them_, and _characterizing their performance_ (assuming they work). This is in hopes that these units can be used **confidently in future designs** on GF180 (well, as much confidence as an analog design can have, I suppose). And maybe it can provide useful silicon data for GF180 as well.

## what is in it?

In the tile, I have opted to include 3 types of **on-chip voltage references**, which can be read out via an **on-chip ADC** (see bonus content) or an **analog pin**, an **active-inductor LC oscillator**, and an **active capacitor** (capacitance multiplier).

![floorplan](docs/assets/refgap_floorplan.png)

| unit                                   | what it is                                                   | why though                                                   |
| -------------------------------------- | ------------------------------------------------------------ | ------------------------------------------------------------ |
| bandgap voltage reference              | Op-amp-less (poor-man's) BJT bandgap voltage reference       | small simple way to get a _somewhat_ temperature stable voltage from BJTs with an NMOS pair substituting for the op-amp |
| chopped bandgap voltage reference      | Less shitty (hopefully) op-amp-less bandgap reference using digital chopper compensation | no op-amp is not great since the mismatch betweeen the BJT currents (due to the NMOS pair substituting for the op-amp) will reduce the stability, so this is a digital compensation method to reclaim some accuracy |
| ZTC voltage reference                  | Classic                                                      | no BJTs, even simpler CMOS voltage reference. takes the least space but not process-independent, and susceptible to aging |
| active-inductor LC oscillator          | gyrator-C inductor (not a spiral inductor)                   | useful for RF circuits where you dont want to fill your entire design with spiral runes. can also be tuned! |
| capacitance multliper/active capacitor | current-mode capacitance multiplier                          | again useful for RF circuits where the capacitance required will occupy too much physical space |

![blocks](docs/assets/refgap_blocks.png)

Honestly, until the tile comes back there is a good chance that these may not function. But on the off chance that they do, I hope this will serve as useful components, or at least useful data, to future designs (especially ambitious RF designs!).

### bonus content

I initially wanted to not use any analog pins, so I opted for a digital readout with an okay-ish ADC. so there is a ratiometric ADC made out of a comparator and a PWM allowing for digital readout of the voltage. The PWM/delta-sigma DAC serves as an input for one leg of the comparator so the digital readout knows the analog voltage in comparison to the DAC. 

![signal flow](docs/assets/refgap_signal_flow.png)

Naturally this is not very good for ...ahem... _metrology_ purposes since we do not know how accurate it is. So now, with the analog pins, the DAC and the ADC can both be characterised!

## why is it?

Well, I finished the Tiny Tapeout workshop and I was wracking my brain for what to do. I realised that I want to tapeout something which would _actually benefit_ from being made in silicon. This ruled out most of the RTL/digital projects, as well, most of those I could prototype with an FPGA. So the decision came naturally to analog.

I know that analog circuitry is fickle and the actual physical characteristics of the layout matter, especially for RF components, and I wanted to validate **useful functional units** for possible future designs on this process.

If it doesn't work, well, that is a datapoint too.

## testing

see docs/info.md for pinout and the measurement procedure!

## why it may not work

