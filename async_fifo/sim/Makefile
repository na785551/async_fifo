SIM ?= iverilog
RUN ?= vvp
TOP = tb_async_fifo
RTL = ../rtl/async_fifo.sv
TB  = ../tb/tb_async_fifo.sv
OUT = async_fifo_sim

.PHONY: all compile run clean
all: run

compile:
	$(SIM) -g2012 -s $(TOP) -o $(OUT) $(RTL) $(TB)

run: compile
	$(RUN) $(OUT) | tee logs/simulation.log

clean:
	rm -f $(OUT) logs/simulation.log

# Example clock-ratio variants:
# make run SIM=iverilog RUN=vvp
# iverilog -g2012 -Ptb_async_fifo.WCLK_HALF=2.5 -Ptb_async_fifo.RCLK_HALF=8.5 \
#   -s tb_async_fifo -o async_fifo_sim ../rtl/async_fifo.sv ../tb/tb_async_fifo.sv
