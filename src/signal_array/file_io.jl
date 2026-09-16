
FILE_TYPE_BY_EXTENSION :: Dict{String, Type} = Dict(
  ".u8"     => UInt8,
  ".u16"    => UInt16,
  ".u32"    => UInt32,
  ".u64"    => UInt64,
  ".u128"   => UInt128,
  ".s8"     => Int8,
  ".s16"    => Int16,
  ".s32"    => Int32,
  ".s64"    => Int64,
  ".s128"   => Int128,
  ".f16"    => Float32,
  ".f32"    => Float32,
  ".f64"    => Float64,
  ".cu8"    => Complex{UInt8},
  ".cu16"   => Complex{UInt16},
  ".cu32"   => Complex{UInt32},
  ".cu64"   => Complex{UInt64},
  ".cu128"  => Complex{UInt128},
  ".cs8"    => Complex{Int8},
  ".cs16"   => Complex{Int16},
  ".cs32"   => Complex{Int32},
  ".cs64"   => Complex{Int64},
  ".cs128"  => Complex{Int128},
  ".cf16"   => Complex{Float32},
  ".cf32"   => Complex{Float32},
  ".cf64"   => Complex{Float64},
)
function file_type_auto(file_path::AbstractString, or_default::Type = ComplexF32)
  _, ext = splitext(file_path)
  get(FILE_TYPE_BY_EXTENSION, ext, or_default)
end

export read_signal_file, write_signal_file
function read_signal_file(file_path::AbstractString;
  InType::Union{Type,Symbol}=:auto,
  OutType::Union{Type,Symbol}=:auto,
  offset::Int=0,
  count::Union{Int,Symbol}=:auto,
  preserve_dbfs::Bool=true)

  if InType == :auto
    InType = file_type_auto(file_path)
  end

  if OutType == :auto
    OutType = InType
  end

  if count == :auto
    count = max(0, filesize(file_path) ÷ sizeof(InType) - offset)
  end

  x = open(file_path, "r") do io
    Mmap.mmap(io, Vector{InType}, count, offset)
  end
  convert_signal(OutType, x; preserve_dbfs=true)
end

function read_signal_file(OutType::Type, file_path::AbstractString; 
  InType::Union{Type,Symbol}=:auto,
  offset::Int=0,
  count::Union{Int,Symbol}=:auto,
  preserve_dbfs::Bool=true)

  read_signal_file(file_path; InType=InType, OutType=OutType, offset=offset, count=count, preserve_dbfs=preserve_dbfs)
end

function write_signal_file(file_path::AbstractString, x::AbstractVector)
  open(file_path, "w") do io
    write(io, x)
  end
end

function list_signal_files(dir_path::AbstractString=".")
  filter(readdir(dir_path)) do name
    name = lowercase(name)
    for ext in keys(FILE_TYPE_BY_EXTENSION)
      if endswith(name, ext)
        return true
      end
    end
    return false
  end
end

export writememh, readmemh
function writememh(file_path::AbstractString, xs::AbstractVector)
  Tx = eltype(xs)
  Tr = real(Tx)

  w = 2 * sizeof(Tr)
  lines = 0
  open(file_path, "w") do io
    for x in xs
      if Tx != Tr
        print(io, string(unsigned(imag(x)), base=16, pad=w))
      end
      println(io, string(unsigned(real(x)), base=16, pad=w))
      lines += 1
    end
  end
  lines
end

function readmemh(file_path::AbstractString, bits::Integer, lanes::Integer=1; Tx::Type=Complex{Int16})
  Tr = real(Tx)
  is_complex = (Tr !== Tx)
  
  components = is_complex ? 2lanes : lanes
  bits_per_component = bits ÷ components
  
  is_float = (Tr == float(Tr))

  is_signed = (is_float || (Tr == signed(Tr)))
  unsigned_modulus = BigInt(1) << bits_per_component
  component_modulus = is_signed ? (unsigned_modulus ÷ 2) : unsigned_modulus

  LINE_RE = r"^\s*([0-9a-fA-F]+)[ \*]?$"
  output = Tx[]
  open(file_path, "r") do io
    for line in readlines(io)
      m = match(LINE_RE, line)
      if m !== nothing
        line = m.captures[1]
      end

      line_components = zeros(BigInt, components)
      x = parse(BigInt, line, base=16)
      for i in 1:components
        y = x % unsigned_modulus
        if y >= component_modulus
          y -= unsigned_modulus
        end
        line_components[i] = y

        x = x ÷ unsigned_modulus
      end

      line_data = zeros(Tx, lanes)
      for i in 1:lanes
        if is_complex
          a = Tr(line_components[2i-1])
          b = Tr(line_components[2i-0])
          line_data[i] = Tx(a, b)
        else
          line_data[i] = Tx(line_components[i])
        end
      end

      append!(output, line_data)
    end
  end

  if lanes > 1
    reshape(output, lanes, :)
  else
    output
  end
end

