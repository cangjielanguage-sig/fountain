/*
Copyright (c) 2025 WuJingrun（吴京润）

Licensed under the Apache License, Version 2.0 (the "License");
you may not use this file except in compliance with the License.
You may obtain a copy of the License at

    http://www.apache.org/licenses/LICENSE-2.0

Unless required by applicable law or agreed to in writing, software
distributed under the License is distributed on an "AS IS" BASIS,
WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
See the License for the specific language governing permissions and
limitations under the License.
 */
package fountain::f_codec.default

/**
```md
| ------------------- | ------------ |
| None(n)             | 0\|0000      |
| 字符串(s)           | 1\|0001      |
| Bool(b)             | 2\|0010      |
| 整数(i)             | 3\|0011      |
| 浮点数(f)           | 4\|0100      |
| BigInt(bi1\|bi2)    | 5\|0101      |
| Decimal(r1)         | 6\|0110      |
| Decimal(r2)         | 7\|0111      |
| Duration(d1)        | 8\|1000      |
| Duration(d2)        | 9\|1001      |
| DateTime(t1)        | 10\|1010     |
| DateTime(t2)        | 11\|1011     |
| list\|array\|set(l) | 12\|1100     |
| map(m)              | 13\|1101     |
| object(o)           | 14\|1110     |
| inputstream(is)     | 15\|1111     |
```
 */
public class DefaultCodec <: Codec & Releasable {
    private static let ZERO_DECIMAL = Decimal(0)
    private static let ZERO_BIGINT = BigInt(0)
    private static let MIN_INT = BigInt(Int64.Min)
    private static let MAX_INT = BigInt(UInt64.Max)
    private static let TEN_POW_NINE = BigInt(10 ** 9)
    private static let typeMurmurHashs = ConcurrentHashMap<TypeInfo, UInt128>()
    private static let typeMurmurNames = ConcurrentHashMap<UInt128, String>()
    private static let typeMurmurCreators = ConcurrentHashMap<UInt128, () -> SimpleDataObject>()
    // 取池项的等待上限是**池初始化参数**（.autocode/bugs/bug-archived-on-20261004.md 7.6）：池耗尽超过它就 WARN 并返回 None，由调用方失败可见。
    // 需要"无限等待"的部署把它设成 Duration.Max（实现仍每轮让出 CPU）。
    private static var byteListOutputBuilder = BytesListOutputStream.builder(
        initSize: 1024, minSize: 1024, maxSize: 1024, maxWaiting: Duration.second * 30)
    private static var fileThreshold = 4096
    private static var bytesPool = ArrayPool<Byte>(
        initSize: 0, minSize: 1, maxSize: 1024, arraySize: 4096, maxWaiting: Duration.second * 30)
    private var size = 0
    private let inputs = ArrayList<BytesCopyTo>()
    /** 编码缓冲的帧头预留量；只有成帧方（f_protocol）需要非 0。 */
    private let headroom: Int64
    public init() {
        headroom = 0
    }
    public init(headroom!: Int64) {
        this.headroom = headroom
    }

    public static func setBytesPool(output: BytesListOutputStreamBuilder): Unit {
        byteListOutputBuilder = output
    }
    /**
     * 按参数重建「编码缓冲池」（`byteListOutputBuilder` 内部的 ArrayListPool），
     * 与下面 `setBytesPool(initSize:…)` 对称 —— 两者的参数都带默认值（默认值与包初始化时用的值一致）。
     * 不要求调用方 import f_pool（f_rpc 就是这样按配置初始化的，见 .autocode/bugs/bug-archived-on-20261004.md 7.6）。
     */
    public static func setBufferPool(initSize!: Int64 = 1024, minSize!: Int64 = 1024, maxSize!: Int64 = 1024,
        maxWaiting!: Duration = Duration.second * 30, localCacheSize!: Int64 = 2): Unit {
        byteListOutputBuilder = BytesListOutputStream.builder(
            initSize: initSize, minSize: minSize, maxSize: maxSize, maxWaiting: maxWaiting,
            localCacheSize: localCacheSize)
    }
    public static func setBytesPool(initSize!: Int64 = 0, minSize!: Int64 = 1, maxSize!: Int64 = 1024, arraySize!: Int64 = 4096,
        maxWaiting!: Duration = Duration.second * 30): Unit {
        bytesPool = ArrayPool<Byte>(initSize: initSize, minSize: minSize, maxSize: maxSize, arraySize: arraySize,
            maxWaiting: maxWaiting)
        fileThreshold = arraySize
    }
    private static func registerCreator(qualifiedName: String, typeMurmur: UInt128, creator: () -> SimpleDataObject): Unit {
        if (let Some(existing) <- typeMurmurNames.addIfAbsent(typeMurmur, qualifiedName)) {
            if (existing != qualifiedName) {
                throw CodecException(
                    'object type murmur ${typeMurmur} collision between ${existing} and ${qualifiedName}')
            }
        }
        typeMurmurCreators.addIfAbsent(typeMurmur, creator)
    }
    public static func registerType<T>(): UInt128 where T <: Object & ObjectData<T> & DataFields<T> {
        let typeInfo = ClassTypeInfo.of<T>()
        let typeMurmur = typeMurmurHashs.computeIfAbsent(typeInfo) {murmurHash(typeInfo.qualifiedName)}
        registerCreator(typeInfo.qualifiedName, typeMurmur, {
            => if (let o: T <- T.dataFields().create() && let x: SimpleDataObject <- o.toData()) {
                x
            } else {
                throw UnreachableException()
            }
        })
        typeMurmur
    }
    /** 上次从 `DataTypeRegistry` 拉取时它的大小（只增不减），用来避免每次未命中都遍历全表。 */
    private static var pulledTypeCount = 0
    /**
     * 把 f_data 侧「`@DataAssist` 自登记」的类型补进本表：注册表存的是「限定名 + 创建者」，
     * 这里用与编码侧相同的规则补算 murmur（`murmurHash(限定名)`）。
     */
    private static func pullRegisteredTypes(): Unit {
        let total = DataTypeRegistry.size
        if (total == pulledTypeCount) {
            return
        }
        for ((name, creator) in DataTypeRegistry.snapshot()) {
            registerCreator(name, murmurHash(name), creator)
        }
        pulledTypeCount = total
    }
    /**
     * 按「限定名 + 创建者」登记对象类型：与 `registerType<T>()` 等价，但**不要求调用方静态满足 T 的约束**。
     *
     * 供框架在宏展开处自动登记跨网络传输的类型（见 .autocode/bugs/bug-archived-on-20261004.md 7.11）：宏是 token 级的、给不出类型约束，
     * 无法对任意参数/返回类型生成 `registerType<T>()` 直调，只能把「运行时探测到的限定名与创建者」交给这里。
     * 键与 `registerType<T>()` 完全一致（都是 murmurHash(限定名)），两种登记方式可混用。
     */
    public static func registerType(qualifiedName: String, creator: () -> SimpleDataObject): Unit {
        registerCreator(qualifiedName, murmurHash(qualifiedName), creator)
    }

    private func lastBuffer(): BytesListOutputStream {
        func getBuf(){
            // 有限超时取池项：取不到就抛，由调用方（写线程）记录可见失败，
            // 而不是无限等待（原实现是 build() 默认 Duration.Max）。
            let buf = byteListOutputBuilder.build(timeout: Duration.second * 5, headroom: headroom).getOrThrow()
            if (!buf.isEmpty) {
                // 池项应当是干净的：这里非空说明池的归还清理/记账出了问题（见 .autocode/bugs/bug-archived-on-20261004.md 六）。
                // 直接抛：编码期失败，绝不会把脏字节写到线上；调用方（写线程）会记录可见错误。
                let dirtyBytes = if (let Some(n) <- buf.byteSize()) {
                    '${n}'
                } else {
                    'unknown'
                }
                throw CodecException('borrowed a non-empty buffer from pool: dirtyBytes=${dirtyBytes}')
            }
            inputs.add(buf)
            buf
        }
        if(inputs.size == 0){
            return getBuf()
        }
        match (inputs[inputs.size - 1]) {
            case x: BytesListOutputStream => x
            case _ => getBuf()
        }
    }
    public func encode(data: Data): Encoder {
        match (data) {
            case x: DataAny => encode(x.data)
            case _: DataNone => encodeNone(lastBuffer())
            case x: DataBool => encode(x.data, lastBuffer())
            case x: DataString => encode(x.data, lastBuffer())
            case x: DataReal => encode(x.data, lastBuffer())
            case x: DataDuration => encode(x.data, lastBuffer())
            case x: DataDateTime => encode(x.data, lastBuffer())
            case x: DataCollection<ArrayList<Byte>, Byte> => encode(x.data)
            case x: DataCollection<Array<Byte>, Byte> => encode(x.data)
            case x: Collection<Data> =>
                let buffer = lastBuffer()
                if (x.isEmpty()) {
                    buffer.write([COLLECTION.value])
                    return this
                }
                let sizeBuf = encodeSizeOfValue(COLLECTION, x.size)
                buffer.write(sizeBuf)
                for (item in x) {
                    encode(item)
                }
                this
            case x: DataInputStream => match (x.data) {
                case f: File => encode(f)
                case x => throw CodecException(
                    'current InputStream cannot be serialized due to without size, which type is ${TypeInfo.of(x)}')
            }
            case x: SimpleDataObject =>
                let buffer = lastBuffer()
                let typeInfo = x.typeInfo
                let typeMurmur = typeMurmurHashs.computeIfAbsent(typeInfo) {
                    murmurHash(typeInfo.qualifiedName)
                }
                // 注册创建者并显式拒绝不同类型之间的 128 位哈希冲突
                registerCreator(typeInfo.qualifiedName, typeMurmur, x.dataCreator())
                encodeBytes(OBJECT, typeMurmur.toBytes(), buffer)
                let sizeBuf = encodeSizeOfEncoded(x.size)
                buffer.write(sizeBuf)
                let instance = x.getData()
                for (f in x.fields()) {
                    encode(f.name)
                    encode(f.get(instance))
                }
                this
            case x: Collection<(Data, Data)> =>
                let buffer = lastBuffer()
                if (x.isEmpty()) {
                    buffer.write([MAP.value])
                    return this
                }
                let sizeBuf = encodeSizeOfValue(MAP, x.size)
                buffer.write(sizeBuf)
                for ((k, v) in x) {
                    encode(k)
                    encode(v)
                }
                this
            case x: Collection<(String, Data)> =>
                let buffer = lastBuffer()
                if (x.isEmpty()) {
                    buffer.write([MAP.value])
                    return this
                }
                let sizeBuf = encodeSizeOfValue(MAP, x.size)
                buffer.write(sizeBuf)
                for ((n, d) in x) {
                    encode(n.toData())
                    encode(d)
                }
                this
            case x => try {
                throw CodecException("Unsupported type: ${TypeInfo.of(x)}")
            } catch (e: Exception) {
                throw CodecException('Unsupported type', e)
            }
        }
    }
    public func encode(data: DataAny): Encoder {
        encode(data.data)
    }
    public func encode<T>(data: T): Encoder where T <: DataFields<T> {
        encode(data.toData())
        this
    }
    private func encodeNone(buffer: BytesListOutputStream): Encoder {
        buffer.write([DataType.NONE.value])
        size++
        this
    }
    public func encodeNone(): Encoder {
        encodeNone(lastBuffer())
    }
    private func encode(value: Bool, buffer: BytesListOutputStream): Encoder {
        buffer.write(if (value) {
            [DataType.BOOL.value | 1]
        } else {
            [DataType.BOOL.value]
        })
        size++
        this
    }
    public func encode(value: Bool): Encoder {
        encode(value, lastBuffer())
    }
    private func encode(value: String, buffer: BytesListOutputStream): Encoder {
        let ss = value.size
        if (ss == 0) {
            buffer.writeByte(DataType.STRING.value)
            size++
        } else {
            size += writeSizeOfValue(STRING, true, ss, false, buffer)
            buffer.write(value.unsafeBytes())
            size += ss
        }
        this
    }
    public func encode(value: String): Encoder {
        encode(value, lastBuffer())
    }
    private func encode(value: Int8, buffer: BytesListOutputStream): Encoder {
        buffer.writeByte(DataType.INT.value | 1 | if (value < 0) {
            1 << 3
        } else {
            0
        })
        buffer.writeByte(UInt8(if (value < 0) {
            !value
        } else {
            value
        }))
        size += 2
        this
    }
    public func encode(value: Int8): Encoder {
        encode(value, lastBuffer())
    }
    private func encode(value: UInt8, buffer: BytesListOutputStream): Encoder {
        buffer.writeByte(DataType.INT.value | 1)
        buffer.writeByte(value)
        size += 2
        this
    }
    public func encode(value: UInt8): Encoder {
        encode(value, lastBuffer())
    }
    private func encode(dataType: DataType, sign: Bool, value: UInt16, buffer: BytesListOutputStream): Encoder {
        let size = if (value <= 0xff) {
            1
        } else {
            2
        }
        buffer.write(Array<Byte>(1 + size) {
            i => if (i == 0) {
                dataType.value | UInt8(size) | if (sign) {
                    0
                } else {
                    1 << 3
                }
            } else {
                UInt8((value >> (8 * (size - i))) & 0xff)
            }
        })
        this.size += 1 + size
        this
    }
    private func encode(value: Int16, buffer: BytesListOutputStream): Encoder {
        let sign = value >= 0
        encode(DataType.INT, sign, if (sign) {
            UInt16(value)
        } else {
            UInt16(!value)
        }, buffer)
    }
    public func encode(value: Int16): Encoder {
        encode(value, lastBuffer())
    }
    private func encode(value: UInt16, buffer: BytesListOutputStream): Encoder {
        encode(DataType.INT, true, value, buffer)
    }
    public func encode(value: UInt16): Encoder {
        encode(value, lastBuffer())
    }
    private func encode(dataType: DataType, sign: Bool, value: UInt32, buffer: BytesListOutputStream): Encoder {
        let size: Int64 = if (value <= 0xff) {
            1
        } else if (value <= 0xffff) {
            2
        } else if (value <= 0xffffff) {
            3
        } else {
            4
        }
        buffer.write(Array<Byte>(1 + size) {
            i => if (i == 0) {
                dataType.value | UInt8(size) | if (sign) {
                    0
                } else {
                    1 << 3
                }
            } else {
                UInt8((value >> (8 * (size - i))) & 0xff)
            }
        })
        this.size += 1 + size
        this
    }
    private func encode(value: Int32, buffer: BytesListOutputStream): Encoder {
        let sign = value >= 0
        encode(DataType.INT, sign, if (sign) {
            UInt32(value)
        } else {
            UInt32(!value)
        }, buffer)
    }
    public func encode(value: Int32): Encoder {
        encode(value, lastBuffer())
    }
    private func encode(value: UInt32, buffer: BytesListOutputStream): Encoder {
        encode(DataType.INT, true, value, buffer)
    }
    public func encode(value: UInt32): Encoder {
        encode(value, lastBuffer())
    }
    private func encode(dataType: DataType, sign: Bool, value: UInt64, buffer: BytesListOutputStream): Encoder {
        let size: Int64 = if (value <= 0xffu64) {
            1
        } else if (value <= 0xffffu64) {
            2
        } else if (value <= 0xffffffu64) {
            3
        } else if (value <= 0xffffffffu64) {
            4
        } else if (value <= 0xffffffffffu64) {
            5
        } else if (value <= 0xffffffffffffu64) {
            6
        } else if (value <= 0xffffffffffffffu64) {
            7
        } else {
            0
        }
        let s = if (size == 0) {
            8
        } else {
            size
        }
        buffer.writeByte(dataType.value | UInt8(size) | if (sign) {
            0
        } else {
            1 << 3
        })
        buffer.writeUInt64BE(value, s)
        this.size += 1 + s
        this
    }
    private func encode(value: Int64, buffer: BytesListOutputStream): Encoder {
        let sign = value >= 0
        encode(DataType.INT, sign, if (sign) {
            UInt64(value)
        } else {
            UInt64(!value)
        }, buffer)
    }
    public func encode(value: Int64): Encoder {
        encode(value, lastBuffer())
    }
    private func encode(value: UInt64, buffer: BytesListOutputStream): Encoder {
        encode(DataType.INT, true, value, buffer)
    }
    public func encode(value: UInt64): Encoder {
        encode(value, lastBuffer())
    }
    private func encode(value: Float16, buffer: BytesListOutputStream): Encoder {
        if (value.isNaN() || value == Float16.Inf || value == -Float16.Inf) {
            throw CodecException('float value must not be NaN or Inf')
        } else {
            encode(DataType.FLOAT, value >= 0.0, value.toBits(), buffer)
        }
    }
    public func encode(value: Float16): Encoder {
        encode(value, lastBuffer())
    }
    private func encode(value: Float32, buffer: BytesListOutputStream): Encoder {
        if (value.isNaN() || value == Float32.Inf || value == -Float32.Inf) {
            throw CodecException('float value must not be NaN or Inf')
        } else {
            encode(DataType.FLOAT, value >= 0.0, value.toBits(), buffer)
        }
    }
    public func encode(value: Float32): Encoder {
        encode(value, lastBuffer())
    }
    private func encode(value: Float64, buffer: BytesListOutputStream): Encoder {
        if (value.isNaN() || value == Float64.Inf || value == -Float64.Inf) {
            throw CodecException('float value must not be NaN or Inf')
        } else {
            encode(DataType.FLOAT, value >= 0.0, value.toBits(), buffer)
        }
    }
    public func encode(value: Float64): Encoder {
        encode(value, lastBuffer())
    }
    private func encodeBigInt2(dataType: DataType, value: BigInt, buffer: BytesListOutputStream): Encoder {
        let sign = value >= ZERO_BIGINT
        let bytes = value.toBytes()
        let sizeBytes = encodeSizeOfValue(dataType, sign, bytes.size, forInt: false)
        buffer.write(sizeBytes)
        buffer.write(bytes)
        size += sizeBytes.size + bytes.size
        this
    }
    private func encodeBytes(dataType: DataType, value: Array<Byte>, buffer: BytesListOutputStream): Encoder {
        let sizeBytes = encodeSizeOfValue(dataType, true, value.size, forInt: false)
        buffer.write(sizeBytes)
        buffer.write(value)
        size += sizeBytes.size + value.size
        this
    }

    private func encode(value: BigInt, buffer: BytesListOutputStream): Encoder {
        if (value >= MIN_INT && value < ZERO_BIGINT) {
            encode(DataType.INT, false, UInt64(!value.toInt64()), buffer)
        } else if (value >= ZERO_BIGINT && value <= MAX_INT) {
            encode(DataType.INT, true, value.toUInt64(), buffer)
        } else {
            encodeBigInt2(DataType.BIGINT, value, buffer)
        }
        this
    }
    public func encode(value: BigInt): Encoder {
        encode(value, lastBuffer())
    }
    private func encode(value: Decimal, buffer: BytesListOutputStream): Encoder {
        let sign = value >= ZERO_DECIMAL
        let scale = value.scale
        let valval = value.value
        if (scale == 0) {
            encode(valval, buffer)
        } else {
            if (valval >= MIN_INT && valval < ZERO_BIGINT) {
                encode(DataType.DECIMAL1, false, UInt64(!valval.toInt64()), buffer)
            } else if (valval >= ZERO_BIGINT && valval <= MAX_INT) {
                encode(DataType.DECIMAL1, true, valval.toUInt64(), buffer)
            } else {
                encodeBigInt2(DataType.DECIMAL2, valval, buffer)
            }
            let scaleBytes = encodeSizeOfEncoded(Int64(scale))
            buffer.write(scaleBytes)
            size += scaleBytes.size
        }
        this
    }
    public func encode(value: Decimal): Encoder {
        encode(value, lastBuffer())
    }
    private func encode(value: Duration, buffer: BytesListOutputStream): Encoder {
        let int = BigInt(value.toSeconds()) * TEN_POW_NINE + BigInt(
            (value - Duration.second * value.toSeconds()).toNanoseconds())
        if (int >= MIN_INT && int < ZERO_BIGINT) {
            encode(DataType.DURATION1, false, UInt64(!(int.toInt64())), buffer)
        } else if (int >= ZERO_BIGINT && int <= MAX_INT) {
            encode(DataType.DURATION1, true, int.toUInt64(), buffer)
        } else {
            encodeBigInt2(DataType.DURATION2, int, buffer)
        }
        this
    }
    public func encode(value: Duration): Encoder {
        encode(value, lastBuffer())
    }
    private func encode(value: DateTime, buffer: BytesListOutputStream): Encoder {
        // 必须用绝对时刻：`value - DateTime.UnixEpoch` 与时区相关（本地时间会多算一个UTC偏移），
        // 解码端再做 `UnixEpoch + duration` 就得到另一个时刻，响应里的消息id与请求对不上（.autocode/bugs/bug-archived-on-20261004.md 7.10）
        let duration = value.toUnixTimeStamp()
        let int = BigInt(duration.toSeconds()) * TEN_POW_NINE + BigInt(
            (duration - Duration.second * duration.toSeconds()).toNanoseconds())
        if (int >= MIN_INT && int < ZERO_BIGINT) {
            encode(DataType.DATETIME1, false, UInt64(!(int.toInt64())), buffer)
        } else if (int >= ZERO_BIGINT && int <= MAX_INT) {
            encode(DataType.DATETIME1, true, int.toUInt64(), buffer)
        } else {
            encodeBigInt2(DataType.DATETIME2, int, buffer)
        }
        this
    }
    public func encode(value: DateTime): Encoder {
        encode(value, lastBuffer())
    }
    
    public func encode(value: Array<Byte>): Encoder {
        let sizeBuf = encodeSizeOfValue(INPUTSTREAM, true, value.size, forInt: true)
        let buffer = lastBuffer()
        buffer.write(sizeBuf)
        buffer.write(value)
        this.size += value.size + sizeBuf.size
        this
    }
    public func encode(data: InputStream, size: Int64): Encoder {
        encode(data, size, false)
    }
    private func encode(data: InputStream, size: Int64, isFile: Bool){
        let sizeBuf = encodeSizeOfValue(INPUTSTREAM, !isFile, size, forInt: true)
        let buffer = lastBuffer()
        buffer.write(sizeBuf)
        inputs.add(PooledBufferBytesCopyTo(data, bytesPool, declaredSize: size))
        this.size += size + sizeBuf.size //+sizeBuf.size是类型头的1字节 + size序列化后的字节数
        this
    }
    public func encode(data: File): Encoder {
        encode(data, data.info.size, true)
        let fileName = data.info.path.fileName.unsafeBytes()
        let sizeBuf = encodeSizeOfEncoded(fileName.size)
        let buffer = lastBuffer()
        buffer.write(sizeBuf)
        buffer.write(fileName)
        this.size += sizeBuf.size + fileName.size
        this
    }
    /** 直接把「类型头 + 最短字节数」写进缓冲，返回写入字节数（热路径用，免去临时数组）。 */
    private func writeSizeOfValue(dataType: DataType, sign: Bool, value: Int64, forInt: Bool,
        buffer: BytesListOutputStream): Int64 {
        let s = if (value <= 0xff) {
            1
        } else if (value <= 0xffff) {
            2
        } else if (value <= 0xffffff) {
            3
        } else if (value <= 0xffffffff) {
            4
        } else if (value <= 0xffffffffff) {
            5
        } else if (value <= 0xffffffffffff) {
            6
        } else if (value <= 0xffffffffffffff) {
            7
        } else if (forInt) {
            0
        } else {
            8
        }
        let ss = if (s == 0) {
            8
        } else {
            s
        }
        buffer.writeByte(dataType.value | UInt8(s) | if (!forInt || sign) {
            0
        } else {
            1 << 3
        })
        buffer.writeUInt64BE(UInt64(value), ss)
        ss + 1
    }
    private func encodeSizeOfValue(dataType: DataType, sign: Bool, value: Int64, forInt!: Bool): Array<Byte> {
        let s = if (value <= 0xff) {
            1
        } else if (value <= 0xffff) {
            2
        } else if (value <= 0xffffff) {
            3
        } else if (value <= 0xffffffff) {
            4
        } else if (value <= 0xffffffffff) {
            5
        } else if (value <= 0xffffffffffff) {
            6
        } else if (value <= 0xffffffffffffff) {
            7
        } else if (forInt) {
            0
        } else {
            8
        }
        let ss = if (s == 0) {
            8
        } else {
            s
        }
        let bytes = Array<Byte>(ss + 1) {
            i => if (i == 0) {
                dataType.value | UInt8(s) | if (!forInt || sign) {
                    0
                } else {
                    1 << 3
                }
            } else {
                UInt8((value >> (8 * (ss - i))) & 0xff)
            }
        }
        bytes
    }
    private func encodeSizeOfValue(dataType: DataType, value: Int64): Array<Byte> {
        encodeSizeOfValue(dataType, true, value, forInt: false)
    }
    private func encodeSizeOfEncoded(size: Int64): Array<Byte> {
        let bytes = if (size <= 0xf) {
            [UInt8(size)]
        } else if (size <= 0xfff) {
            [1u8 << 4u8 | UInt8(size >> 8), UInt8(size & 0xff)]
        } else if (size <= 0xfffff) {
            [2u8 << 4u8 | UInt8(size >> 16), UInt8(size >> 8 & 0xff), UInt8(size & 0xff)]
        } else if (size <= 0xfffffff) {
            [3u8 << 4u8 | UInt8(size >> 24), UInt8(size >> 16 & 0xff), UInt8(size >> 8 & 0xff), UInt8(size & 0xff)]
        } else if (size <= 0xfffffffff) {
            [4u8 << 4u8 | UInt8(size >> 32), UInt8(size >> 24 & 0xff), UInt8(size >> 16 & 0xff), UInt8(size >> 8 & 0xff),
                UInt8(size & 0xff)]
        } else if (size <= 0xfffffffffff) {
            [5u8 << 4u8 | UInt8(size >> 40), UInt8(size >> 32 & 0xff), UInt8(size >> 24 & 0xff), UInt8(size >> 16 & 0xff),
                UInt8(size >> 8 & 0xff), UInt8(size & 0xff)]
        } else if (size <= 0xfffffffffffff) {
            [6u8 << 4u8 | UInt8(size >> 48), UInt8(size >> 40 & 0xff), UInt8(size >> 32 & 0xff), UInt8(size >> 24 & 0xff),
                UInt8(size >> 16 & 0xff), UInt8(size >> 8 & 0xff), UInt8(size & 0xff)]
        } else if (size <= 0xfffffffffffffff) {
            [7u8 << 4u8 | UInt8(size >> 56), UInt8(size >> 48 & 0xff), UInt8(size >> 40 & 0xff), UInt8(size >> 32 & 0xff),
                UInt8(size >> 24 & 0xff), UInt8(size >> 16 & 0xff), UInt8(size >> 8 & 0xff), UInt8(size & 0xff)]
        } else {
            [8u8 << 4u8, UInt8(size >> 56 & 0xff), UInt8(size >> 48 & 0xff), UInt8(size >> 40 & 0xff),
                UInt8(size >> 32 & 0xff), UInt8(size >> 24 & 0xff), UInt8(size >> 16 & 0xff), UInt8(size >> 8 & 0xff),
                UInt8(size & 0xff)]
        }
        bytes
    }
    private func decodeSizeOfEncoded(input: InputStream): Int64 {
        var bytes = [0u8]
        var size = input.read(bytes)
        if (size == 0) {
            throw CodecException('size of bytes to decode must not be zero')
        }
        let head = bytes[0]
        if(head <= 0xf){
            return Int64(head)
        }
        bytes = Array<Byte>(Int64(head >> 4), repeat: 0)
        size = input.read(bytes)
        if (size < bytes.size) {
            throw CodecException(
                'size of bytes to decode is less than encoded in head, head: ${toHex(head)}, actual: ${bytes.size}')
        }
        if (size == 1) {
            Int64(head & 0x0f) << 8 | Int64(bytes[0])
        } else if (size == 2) {
            Int64(head & 0x0f) << 16 | Int64(bytes[0]) << 8 | Int64(bytes[1])
        } else if (size == 3) {
            Int64(head & 0x0f) << 24 | Int64(bytes[0]) << 16 | Int64(bytes[1]) << 8 | Int64(bytes[2])
        } else if (size == 4) {
            Int64(head & 0x0f) << 32 | Int64(bytes[0]) << 24 | Int64(bytes[1]) << 16 | Int64(bytes[2]) << 8 | Int64(bytes[3])
        } else if (size == 5) {
            Int64(head & 0x0f) << 40 | Int64(bytes[0]) << 32 | Int64(bytes[1]) << 24 | Int64(bytes[2]) << 16 |
                Int64(bytes[3]) << 8 | Int64(bytes[4])
        } else if (size == 6) {
            Int64(head & 0x0f) << 48 | Int64(bytes[0]) << 40 | Int64(bytes[1]) << 32 | Int64(bytes[2]) << 24 |
                Int64(bytes[3]) << 16 | Int64(bytes[4]) << 8 | Int64(bytes[5])
        } else if (size == 7) {
            Int64(head & 0x0f) << 56 | Int64(bytes[0]) << 48 | Int64(bytes[1]) << 40 | Int64(bytes[2]) << 32 |
                Int64(bytes[3]) << 24 | Int64(bytes[4]) << 16 | Int64(bytes[5]) << 8 | Int64(bytes[6])
        } else {
            Int64(bytes[0]) << 56 | Int64(bytes[1]) << 48 | Int64(bytes[2]) << 40 | Int64(bytes[3]) << 32 |
                Int64(bytes[4]) << 24 | Int64(bytes[5]) << 16 | Int64(bytes[6]) << 8 | Int64(bytes[7])
        }
    }
    public func finish(): BytesCopyTo {
        ChainedBytesCopyTo(inputs.unsafeData())
    }
    /**
     * 释放本 codec 占用的全部池项（幂等）。释放后不可再用于 encode。
     * 调用方若只做 decode，或不打算把编码结果写出，也必须调用本方法。
     */
    public func release(): Unit {
        for (x in inputs) {
            if (let r: Releasable <- x) {
                r.release()
            }
        }
    }

    private func parseInt64(head: Byte, sign: Bool, bytes: Array<Byte>): Int64 {
        let s = bytes.size
        var v = if (s == 1) {
            Int64(bytes[0])
        } else if (s == 2) {
            Int64(bytes[0]) << 8 | Int64(bytes[1])
        } else if (s == 3) {
            Int64(bytes[0]) << 16 | Int64(bytes[1]) << 8 | Int64(bytes[2])
        } else if (s == 4) {
            Int64(bytes[0]) << 24 | Int64(bytes[1]) << 16 | Int64(bytes[2]) << 8 | Int64(bytes[3])
        } else if (s == 5) {
            Int64(bytes[0]) << 32 | Int64(bytes[1]) << 24 | Int64(bytes[2]) << 16 | Int64(bytes[3]) << 8 | Int64(bytes[4])
        } else if (s == 6) {
            Int64(bytes[0]) << 40 | Int64(bytes[1]) << 32 | Int64(bytes[2]) << 24 | Int64(bytes[3]) << 16 |
                Int64(bytes[4]) << 8 | Int64(bytes[5])
        } else if (s == 7) {
            Int64(bytes[0]) << 48 | Int64(bytes[1]) << 40 | Int64(bytes[2]) << 32 | Int64(bytes[3]) << 24 |
                Int64(bytes[4]) << 16 | Int64(bytes[5]) << 8 | Int64(bytes[6])
        } else {
            Int64(bytes[0]) << 56 | Int64(bytes[1]) << 48 | Int64(bytes[2]) << 40 | Int64(bytes[3]) << 32 |
                Int64(bytes[4]) << 24 | Int64(bytes[5]) << 16 | Int64(bytes[6]) << 8 | Int64(bytes[7])
        }
        v = if (sign) {
            v
        } else {
            !v
        }
        if ((sign && v < 0) || (!sign && v > 0)) {
            throw CodecException(
                'current data head is ${toHex(head)}, but sign mark is opposite to actual value, value: ${v}, bytes: ${bytes}.')
        }
        v
    }
    /**
     * 按线上声明的长度准备字节缓冲。**分配之前**先确认它不超过输入的剩余字节数：
     * 帧的 len 只限住“可读字节数”，挡不住 `Array<Byte>(声明长度)` —— 载荷里一个损坏/恶意的长度字段
     * 就足以让这里尝试分配 TB 级内存（见 .autocode/bugs/bug-archived-on-20261004.md 7.1）。输入不支持报剩余量（非帧内解码）时退化为原行为。
     */
    private func checkedBuffer(input: InputStream, declared: Int64, what: String): Array<Byte> {
        if (declared < 0) {
            throw CodecException('${what} declares negative size ${declared}')
        }
        if (let bounded: SizeBoundedInput <- input) {
            let remaining = bounded.remainingBytes
            if (declared > remaining) {
                throw CodecException('${what} declares ${declared} bytes but only ${remaining} bytes left in frame')
            }
        }
        Array<Byte>(declared, repeat: 0)
    }
    public func decodeData(input: InputStream): Data {
        // decodeSizeOfEncoded(input)
        var bytes = [0u8]
        var size = input.read(bytes)
        if (size <= 0) {
            // 读到 0（或 -1）字节 = 写端已关闭，而这里正处在“装配中” ⇒ 消息不完整，必须抛
            throw CodecException('input closed while decoding data: message is incomplete')
        } else if (bytes[0] == 0) {
            return DataNone.INSTANCE
        } else if (bytes[0] <= 0x0f) {
            throw CodecException('Illegal serialization header ${toHex(bytes[0])}')
        }
        let head = bytes[0]
        let dataType = head & 0xf0
        if (dataType == DataType.STRING.value) {
            let ss = Int64(head & 0x0f)
            if (ss == 0) {
                return ''.toData()
            }
            bytes = Array<Byte>(ss, repeat: 0)
            size = input.read(bytes)
            if (size < ss) {
                throw CodecException('current data head is ${toHex(head)} but read ${size} bytes')
            }
            size = parseInt64(head, true, bytes)
            bytes = checkedBuffer(input, size, 'string')
            size = input.read(bytes)
            if (size < bytes.size) {
                throw CodecException('size of string is less than encoded ${size}')
            }
            String.unsafeUtf8(bytes).toData()
        } else if (dataType == DataType.BOOL.value) {
            match (head & 0xf) {
                case 0x01 => DataBool.TRUE
                case 0x00 => DataBool.FALSE
                case _ => throw CodecException(
                    'current data head is ${toHex(head)}, it is type of BOOL but illegal value')
            }
        } else if (dataType == DataType.INT.value) {
            var s = Int64(head & 0x07)
            if (s == 0) {
                s = 8
            }
            bytes = Array<Byte>(s, repeat: 0)
            size = input.read(bytes)
            if (size < s) {
                throw CodecException('current data head is ${toHex(head)}, but read ${size} bytes')
            }
            let sign = (head & 0x08) == 0
            var value = match (s) {
                case 1 => UInt64(bytes[0])
                case 2 => UInt64(bytes[0]) << 8 | UInt64(bytes[1])
                case 3 => UInt64(bytes[0]) << 16 | UInt64(bytes[1]) << 8 | UInt64(bytes[2])
                case 4 => UInt64(bytes[0]) << 24 | UInt64(bytes[1]) << 16 | UInt64(bytes[2]) << 8 | UInt64(bytes[3])
                case 5 => UInt64(bytes[0]) << 32 | UInt64(bytes[1]) << 24 | UInt64(bytes[2]) << 16 | UInt64(bytes[3]) <<
                    8 | UInt64(bytes[4])
                case 6 => UInt64(bytes[0]) << 40 | UInt64(bytes[1]) << 32 | UInt64(bytes[2]) << 24 | UInt64(bytes[3]) <<
                    16 | UInt64(bytes[4]) << 8 | UInt64(bytes[5])
                case 7 => UInt64(bytes[0]) << 48 | UInt64(bytes[1]) << 40 | UInt64(bytes[2]) << 32 | UInt64(bytes[3]) <<
                    24 | UInt64(bytes[4]) << 16 | UInt64(bytes[5]) << 8 | UInt64(bytes[6])
                case 8 => UInt64(bytes[0]) << 56 | UInt64(bytes[1]) << 48 | UInt64(bytes[2]) << 40 | UInt64(bytes[3]) <<
                    32 | UInt64(bytes[4]) << 24 | UInt64(bytes[5]) << 16 | UInt64(bytes[6]) << 8 | UInt64(bytes[7])
                case _ => throw UnreachableException()
            }
            if (sign) {
                value.toData()
            } else {
                (!Int64(value)).toData()
            }
        } else if (dataType == DataType.FLOAT.value) {
            match (head & 0x0f) {
                case x where x >= 0 && x <= 8 => ()
                case _ => throw CodecException('${toHex(head)} is illegal float head')
            }
            var s = Int64(head & 0x07)
            if (s == 0) {
                s = 8
            }
            bytes = Array<Byte>(s, repeat: 0)
            size = input.read(bytes)
            if (size < s) {
                throw CodecException('current data head is ${toHex(head)}, but read ${size} bytes')
            }
            let sign = (head & 0x08) == 0
            match (s) {
                case 1 =>
                    let float = Float16.fromBits(UInt16(bytes[0]))
                    float.toData()
                case 2 =>
                    let float = Float16.fromBits(UInt16(bytes[0]) << 8 | UInt16(bytes[1]))
                    float.toData()
                case 3 =>
                    let float = Float32.fromBits(UInt32(bytes[0]) << 16 | UInt32(bytes[1]) << 8 | UInt32(bytes[2]))
                    float.toData()
                case 4 =>
                    let float = Float32.fromBits(
                        UInt32(bytes[0]) << 24 | UInt32(bytes[1]) << 16 | UInt32(bytes[2]) << 8 | UInt32(bytes[3]))
                    float.toData()
                case 5 =>
                    let float = Float64.fromBits(
                        UInt64(bytes[0]) << 32 | UInt64(bytes[1]) << 24 | UInt64(bytes[2]) << 16 | UInt64(bytes[3]) << 8 |
                            UInt64(bytes[4]))
                    float.toData()
                case 6 =>
                    let float = Float64.fromBits(
                        UInt64(bytes[0]) << 40 | UInt64(bytes[1]) << 32 | UInt64(bytes[2]) << 24 | UInt64(bytes[3]) << 16 |
                            UInt64(bytes[4]) << 8 | UInt64(bytes[5]))
                    float.toData()
                case 7 =>
                    let float = Float64.fromBits(
                        UInt64(bytes[0]) << 48 | UInt64(bytes[1]) << 40 | UInt64(bytes[2]) << 32 | UInt64(bytes[3]) << 24 |
                            UInt64(bytes[4]) << 16 | UInt64(bytes[5]) << 8 | UInt64(bytes[6]))
                    float.toData()
                case 8 =>
                    let float = Float64.fromBits(
                        UInt64(bytes[0]) << 56 | UInt64(bytes[1]) << 48 | UInt64(bytes[2]) << 40 | UInt64(bytes[3]) << 32 |
                            UInt64(bytes[4]) << 24 | UInt64(bytes[5]) << 16 | UInt64(bytes[6]) << 8 | UInt64(bytes[7]))
                    float.toData()
                case _ => throw UnreachableException()
            }
        } else if (dataType == DataType.BIGINT.value) {
            readBigInt2(head, input).toData()
        } else if (dataType == DataType.DECIMAL1.value) {
            let valval = readBigInt1(head, input)
            let scale = Int32(decodeSizeOfEncoded(input))
            Decimal(valval, scale).toData()
        } else if (dataType == DataType.DECIMAL2.value) {
            let valval = readBigInt2(head, input)
            let scale = Int32(decodeSizeOfEncoded(input))
            Decimal(valval, scale).toData()
        } else if (dataType == DataType.DURATION1.value) {
            readDuration1(head, input).toData()
        } else if (dataType == DataType.DURATION2.value) {
            readDuration2(head, input).toData()
        } else if (dataType == DataType.DATETIME1.value) {
            // 与 encode(DateTime) 对称：按绝对时刻还原
            DateTime.fromUnixTimeStamp(readDuration1(head, input)).toData()
        } else if (dataType == DataType.DATETIME2.value) {
            DateTime.fromUnixTimeStamp(readDuration2(head, input)).toData()
        } else if (dataType == DataType.COLLECTION.value) {
            // 空集合：编码侧只写一个 head 字节、低半字节 0（不写长度字节，见 `encode` 的 `x.isEmpty()` 分支），
            // 与字符串分支的 `ss == 0` 是同一约定 —— 这里必须直接返回空集合，
            // 否则会去读长度字节、`parseInt64` 拿到长度 0 的数组后在 else 分支索引 bytes[0] 越界
            // （实测表现：RPC 客户端用 DataAny 中性解码，收到"params 为空"的响应就断链，
            // 见 .autocode/bugs/bug-archived-on-20261004.md）
            let s = Int64(head & 0x0f)
            if (s == 0) {
                DataList()
            } else {
                let list = DataList()
                bytes = Array<Byte>(s, repeat: 0)
                size = input.read(bytes)
                if (size < s) {
                    throw CodecException('current data head is ${toHex(head)}, but read ${size} bytes')
                }
                size = parseInt64(head, true, bytes)
                for (_ in 0..size) {
                    list.add(decodeData(input))
                }
                list
            }
        } else if (dataType == DataType.MAP.value) {
            // 空映射：同空集合（低半字节 0 = 没有长度字节）
            let s = Int64(head & 0x0f)
            if (s == 0) {
                DataTuples()
            } else {
                let tuples = DataTuples()
                bytes = Array<Byte>(s, repeat: 0)
                size = input.read(bytes)
                if (size < s) {
                    throw CodecException('current data head is ${toHex(head)}, but read ${size} bytes')
                }
                size = parseInt64(head, true, bytes)
                for (_ in 0..size) {
                    let key = decodeData(input)
                    let value = decodeData(input)
                    tuples.add(key, value)
                }
                tuples
            }
        } else if (dataType == DataType.OBJECT.value) {
            let murmur = UInt128.fromBytes(readBytes(head, input))
            // 类型创建者只在本进程“编码过该类型”时才登记；只解码不编码的一侧（客户端第一次收响应、
            // 服务端第一次收请求）会走到这里。用下标取值会抛 NoneValueException，上层再一包装就成了
            // 难以定位的错误（曾表现为消息id格式化时的空指针），这里显式报出哈希与补救办法。
            var registered = typeMurmurCreators.get(murmur)
            if (registered.isNone()) {
                // 本进程可能只解码不编码（客户端第一次收响应 / 服务端第一次收请求 / 嵌套对象字段）：
                // f_data 侧的注册表里由 @DataAssist 生成的类在包初始化时自行登记过，这里补登记再重试（.autocode/bugs/bug-archived-on-20261004.md 7.11）
                pullRegisteredTypes()
                registered = typeMurmurCreators.get(murmur)
            }
            let creator = match (registered) {
                case Some(c) => c
                case _ => throw CodecException(
                    'object type murmur ${murmur} is not registered in this process; encode it here once, or call DefaultCodec.registerType<T>() on this side')
            }
            let object = creator()
            size = decodeSizeOfEncoded(input)
            for (_ in 0..size) {
                let name = match (decodeData(input)) {
                    case x: DataString => x.data
                    case x => throw CodecException(
                        'current data head is ${toHex(head)} and it need a string as item name, but it is ${TypeInfo.of(x)}')
                }
                let value = decodeData(input)
                object.set(name, value)
            }
            object
        } else if (dataType == DataType.INPUTSTREAM.value) {
            var s = Int64(head & 0x07)
            if (s == 0) {
                s = 8
            }
            let f = head & 0x08
            bytes = Array<Byte>(s, repeat: 0)
            size = input.read(bytes)
            if (size < s) {
                throw CodecException('current data head is ${toHex(head)}, but read size is ${size}')
            }
            size = parseInt64(head, true, bytes)
            if (size <= fileThreshold) {
                if (size == 0) {
                    return (Array<Byte>()).toData()
                }
                let declared = size
                let array = checkedBuffer(input, declared, 'inputstream payload')
                let read = input.read(array)
                if (read != declared) {
                    // 没读满 = 消息不完整（截断）；绝不能零填充后当成完整消息返回
                    throw CodecException('payload is incomplete: declared ${declared} bytes, but read ${read}')
                }
                return if (f == 0) {
                    array.toData()
                } else {
                    let fileNameSize = decodeSizeOfEncoded(input)
                    bytes = checkedBuffer(input, fileNameSize, 'file name')
                    size = input.read(bytes)
                    if (size < fileNameSize) {
                        throw CodecException(
                            'current data head is ${toHex(head)}, file name need ${fileNameSize} bytes, but read ${size}')
                    }
                    let fileName = String.unsafeUtf8(bytes)
                    let dir = '/tmp/tmpFile${UUID.random()}'
                    if(!exists(dir)){
                        Directory.create(dir)
                    }
                    let file = File.create('${dir}/${fileName}')
                    file.write(array)
                    file.seek(Begin(0))
                    file.toData()
                }
            }
            let dir = '/tmp/tmpFile${UUID.random()}'
            if(!exists(dir)){
                Directory.create(dir)
            }
            let file = File.createTemp(dir)
            let buffer = match (bytesPool.get()) {
                case Some(b) => b
                // 池耗尽（超过该池的 maxWaiting）时不能"静默跳过写文件"：那会把内容缺失的 File 交给上层。
                case _ => throw CodecException(
                    'cannot borrow a buffer to write the received file payload (${size} bytes): bytes pool is exhausted')
            }
            try{
                var remain = size
                while (remain > 0) {
                    let readSize = input.read(buffer)
                    if (readSize <= 0) {
                        // 读到 0（或 -1）字节 = 写端已关闭，而载荷还差 remain 字节 ⇒ 不完整
                        throw CodecException('payload is incomplete: ${remain} bytes unread')
                    }
                    let take = if (readSize < remain) { readSize } else { remain }
                    file.write(buffer[0..take])
                    remain -= take
                }
            }finally{
                bytesPool.giveBack(buffer)
            }
            if (f != 0) {
                let fileNameSize = decodeSizeOfEncoded(input)
                bytes = checkedBuffer(input, fileNameSize, 'file name')
                size = input.read(bytes)
                if (size < fileNameSize) {
                    throw CodecException(
                        'current data head is ${toHex(head)}, file name need ${fileNameSize} bytes, but read ${size}')
                }
                let fileName = String.unsafeUtf8(bytes)
                let path = '${dir}/${fileName}'
                let srcPath = file.info.path
                file.close()
                rename(srcPath, to: Path(path), overwrite: false)
                return File(path, Read).toData()
            }
            file.toData()
        } else {
            throw UnreachableException()
        }
    }
    public func decode<T>(input: InputStream): ?T where T <: FromToData {
        let d = T.tryFromData(decodeData(input))
        match (d) {
            case x: T => x
            case x: ?T => x
            case _ => throw UnreachableException()
        }
    }
    private func readDuration1(head: Byte, input: InputStream) {
        let valval = readBigInt1(head, input)
        let seconds = valval / TEN_POW_NINE
        let nanos = valval - seconds * TEN_POW_NINE
        Duration.second * seconds.toInt64() + Duration.nanosecond * nanos.toInt64()
    }
    private func readDuration2(head: Byte, input: InputStream) {
        let valval = readBigInt2(head, input)
        let seconds = valval / TEN_POW_NINE
        let nanos = valval - seconds * TEN_POW_NINE
        Duration.second * seconds.toInt64() + Duration.nanosecond * nanos.toInt64()
    }
    private func readBigInt1(head: Byte, input: InputStream) {
        var s = Int64(head & 0x07)
        if (s == 0) {
            s = 8
        }
        let bytes = Array<Byte>(s, repeat: 0)
        size = input.read(bytes)
        if (size < s) {
            throw CodecException('current data head is ${toHex(head)}, but read ${size} bytes')
        }
        let sign = (head & 0x08) == 0
        BigInt(parseInt64(head, sign, bytes))
    }
    private func readBigInt2(head: Byte, input: InputStream) {
        BigInt(readBytes(head, input))
    }
    private func readBytes(head: Byte, input: InputStream){
        var s = Int64(head & 0x0f)
        var bytes = Array<Byte>(s, repeat: 0)
        size = input.read(bytes)
        if (size < s) {
            throw CodecException('current data ehad is ${toHex(head)}, but read ${size} bytes')
        }
        s = parseInt64(head, true, bytes)
        let sizeBytes = bytes
        bytes = Array<Byte>(s, repeat: 0)
        size = input.read(bytes)
        if (size < s) {
            throw CodecException('current data head is ${toHex(head)}, but read size of value is ${size}, need ${s}(bytes of need size: ${sizeBytes})')
        }
        bytes
    }
}
