using Pkg
Pkg.activate(@__DIR__)
Pkg.add("KernelAbstractions")
Pkg.add("CUDA")
path = joinpath(@__DIR__,"src","TrafficIntersection.jl")
s = read(path,String)
if !occursin("include(\"gpu.jl\")",s)
    idx = findlast(r"(?m)^end(?:\s*#.*)?\s*$",s)
    isnothing(idx) && error("Cannot locate final module end")
    # The final end is the module terminator in the supplied project.
    cp(path,path*".before_gpu";force=true)
    write(path,s[1:prevind(s,first(idx))]*"include(\"gpu.jl\")\n\n"*s[first(idx):end])
end
Pkg.precompile()
