package overview

import (
	"context"
	"os/exec"
	"path/filepath"
	"strconv"
	"strings"
	"time"

	"golang.org/x/sys/windows"
)

// The NVIDIA driver installs nvidia-smi in the system directory.
func readNvidiaPhoneSensors(ctx context.Context) PhoneSensors {
	dir, err := windows.GetSystemDirectory()
	if err != nil {
		return PhoneSensors{}
	}
	ctx, cancel := context.WithTimeout(ctx, 5*time.Second)
	defer cancel()
	cmd := exec.CommandContext(ctx, filepath.Join(dir, "nvidia-smi.exe"),
		"--query-gpu=utilization.gpu,temperature.gpu,memory.used,memory.total", "--format=csv,noheader,nounits")
	configureCommand(cmd)
	output, err := cmd.Output()
	if err != nil {
		return PhoneSensors{}
	}
	return nvidiaSensors(string(output))
}

// Each line is one GPU: load %, temperature C, memory used and total in MiB.
// The busiest is shown; a value the driver cannot tell is left out.
func nvidiaSensors(output string) PhoneSensors {
	var out PhoneSensors
	for _, line := range strings.Split(output, "\n") {
		fields := strings.Split(line, ",")
		if len(fields) != 4 {
			continue
		}
		number := func(index int, maximum float64) *float64 {
			value, err := strconv.ParseFloat(strings.TrimSpace(fields[index]), 64)
			if err != nil || !validSensor(&value, maximum) {
				return nil
			}
			return &value
		}
		load := number(0, 100)
		if load == nil || (out.GPU != nil && *load <= *out.GPU) {
			continue
		}
		out.GPU, out.GPUTemperature, out.GPUMemory = load, number(1, 150), nil
		if used, total := number(2, 1e7), number(3, 1e7); used != nil && total != nil && *total > 0 && *used <= *total {
			out.GPUMemory = &PhoneSpace{Used: uint64(*used) << 20, Total: uint64(*total) << 20}
		}
	}
	return out
}
