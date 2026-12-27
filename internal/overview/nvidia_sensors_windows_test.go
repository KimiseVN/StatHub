package overview

import "testing"

func TestNvidiaSensors(t *testing.T) {
	got := nvidiaSensors("5, 40, 100, 8192\r\n95, 66, 9124, 16311\r\n")
	if got.GPU == nil || *got.GPU != 95 || got.GPUTemperature == nil || *got.GPUTemperature != 66 {
		t.Fatalf("busiest GPU not read: %+v", got)
	}
	if got.GPUMemory == nil || got.GPUMemory.Used != 9124<<20 || got.GPUMemory.Total != 16311<<20 {
		t.Fatalf("memory = %+v", got.GPUMemory)
	}
	got = nvidiaSensors("3, [N/A], [N/A], [N/A]\n")
	if got.GPU == nil || got.GPUTemperature != nil || got.GPUMemory != nil {
		t.Fatalf("unknown values: %+v", got)
	}
	if got := nvidiaSensors("NVIDIA-SMI has failed\n"); got.GPU != nil {
		t.Fatalf("an error was read as a GPU: %+v", got)
	}
}
