Copy the contents of this archive into the existing Julia project root (where Project.toml is). Merge src, examples and docs directories. Existing CPU files are not replaced.
Run in PowerShell:
  nvidia-smi
  julia --project=. install_gpu.jl
  julia --project=. --threads=4 -e "using Pkg; Pkg.test()"
  julia --project=. --threads=4 examples/benchmark_gpu.jl
  python examples/plot_gpu.py
Requires a supported NVIDIA GPU and working driver. CUDA is installed into the existing environment by the installer. The installer saves a backup of the module before inserting the include. GPU script verifies correctness before measuring. No actual measurements are bundled. Julia and GPU execution were not available during preparation. API checked against the pinned TwinSim source. Assumes the original Intersection fields and functions have not changed.
