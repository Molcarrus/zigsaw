pub const ValueType = enum {
    number,
    boolean,
    text,
    any,

    pub fn accepts(slot: ValueType, value: ValueType) bool {
        return slot == .any or slot == value;
    }
};

pub const Text = struct {
    pub const capacity = 32;
    buf: [capacity]u8 = undefined,
    len: u8 = 0,

    pub fn init(s: []const u8) Text {
        var t: Text = .{};
        const n = @min(s.len, capacity);
        @memcpy(t.buf[0..n], s[0..n]);
        t.len = @intCast(n);

        return t;
    }

    pub fn slice(t: *const Text) []const u8 {
        return t.buf[0..t.len];
    }
};

pub const Literal = union(enum) {
    number: f64,
    boolean: bool,
    text: Text,

    pub fn valueType(l: Literal) ValueType {
        return switch (l) {
            .number => .number,
            .boolean => .boolean,
            .text => .text,
        };
    }
};
