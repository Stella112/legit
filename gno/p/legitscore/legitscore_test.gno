package legitscore

import "testing"

func TestScore(t *testing.T) {
	cases := []struct {
		name string
		in   [10]int // sold clones paid refunds onTime late revSum revCount disputes selfDealing
		want int
	}{
		{"no history is neutral", [10]int{}, 60},
		{"perfect", [10]int{100, 0, 100, 0, 10, 0, 50, 10, 0, 0}, 100},
		{"only clones", [10]int{0, 3, 0, 0, 0, 0, 0, 0, 0, 0}, 30},
		{"one clone in five sales halves clean", [10]int{5, 1, 0, 0, 0, 0, 0, 0, 0, 0}, 55},
		{"half late", [10]int{10, 0, 10, 0, 1, 1, 0, 0, 0, 0}, 77},
		{"one star reviews", [10]int{10, 0, 10, 0, 1, 0, 1, 1, 0, 0}, 84},
		{"refund penalty capped at 20", [10]int{100, 0, 10, 10, 10, 0, 50, 10, 0, 0}, 80},
		{"dispute penalty capped at 10", [10]int{100, 0, 10, 0, 10, 0, 50, 10, 10, 0}, 90},
		{"self-dealing capped at 20", [10]int{100, 0, 10, 0, 10, 0, 50, 10, 0, 10}, 80},
		{"worst clamps to zero", [10]int{0, 9, 1, 9, 0, 9, 0, 9, 9, 9}, 0},
		{"negative inputs clamp", [10]int{-5, -1, -1, -1, -1, -1, -1, -1, -1, -1}, 60},
		{"huge inputs do not overflow", [10]int{1 << 62, 0, 1 << 62, 0, 1 << 62, 0, 1 << 62, 1 << 62, 0, 0}, 84},
	}
	for _, c := range cases {
		i := c.in
		got := Score(i[0], i[1], i[2], i[3], i[4], i[5], i[6], i[7], i[8], i[9])
		if got != c.want {
			t.Errorf("%s: got %d want %d", c.name, got, c.want)
		}
	}
}

func TestFlagsAndRefunds(t *testing.T) {
	if got := RiskFlags(0, 0, 0, 0, 0, 0); got != "NONE" {
		t.Error(got)
	}
	if got := RiskFlags(1, 1, 1, 5, 10, 1); got != "OVERDUE,CLONES,DISPUTES,HIGH_REFUNDS,SELF_DEALING" {
		t.Error(got)
	}
	if got := RiskFlags(0, 0, 0, 1, 10, 0); got != "NONE" {
		t.Error(got)
	}
	if RefundPercent(1, 4) != 25 || RefundPercent(0, 0) != 0 || RefundPercent(3, 0) != 100 {
		t.Error("refund percent")
	}
}
