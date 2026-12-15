package swap

import (
	"chain"
	"testing"

	"gno.land/p/nt/testutils/v0"
	"gno.land/p/nt/uassert/v0"
	"gno.land/r/g1ktlhgfn5rs6g3knqettqdyufjv3d8f376ful4m/legit/core/v1"
	"gno.land/r/g1ktlhgfn5rs6g3knqettqdyufjv3d8f376ful4m/legit/registry/v1"
	"gno.land/r/gnoland/wugnot"
)

const self = "gno.land/r/g1ktlhgfn5rs6g3knqettqdyufjv3d8f376ful4m/legit/swap/v1"

var (
	adminAddr = address("g1ktlhgfn5rs6g3knqettqdyufjv3d8f376ful4m")
	maker     = testutils.TestAddress("maker")
	ade       = testutils.TestAddress("ade")
	bank      = testutils.TestAddress("bank")
	buyer     = testutils.TestAddress("buyer")
	bankHash  = "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"
)

// Covers the guards and the wugnot path. The GnoSwap leg needs live liquidity and is
// exercised on Onyx, not here.
func TestPayInvoice(cur realm, t *testing.T) {
	testing.SetRealm(testing.NewUserRealm(adminAddr))
	registry.AddIssuer(cross(cur), maker, "Sample Pharma Ltd", registry.KindMaker, "")
	testing.SetRealm(testing.NewUserRealm(maker))
	registry.AddOutlet(cross(cur), ade, "Ade Pharmacy", "oshodi", registry.OutletKindOutlet)
	testing.SetRealm(testing.NewUserRealm(ade))
	core.BindPayee(cross(cur), bank, bankHash)
	id := core.CreateInvoice(cross(cur), 3000, "N3", "", 100, "goods", "")

	testing.SetRealm(testing.NewUserRealm(buyer))
	testing.SetOriginSend(chain.Coins{{"ugnot", 10000}})
	wugnot.Deposit(cross(cur))
	testing.SetOriginSend(chain.Coins{})
	pay := func(inv, token string, maxIn int64) func() {
		return func() { PayInvoice(cross(cur), inv, token, maxIn, "", 0) }
	}
	uassert.AbortsWithMessage(t, cur, "legit: TOKEN_NOT_ALLOWED", pay(id, core.WugnotKey, 5000))
	testing.SetRealm(testing.NewUserRealm(adminAddr))
	registry.AllowToken(cross(cur), core.WugnotKey, "wugnot")
	testing.SetRealm(testing.NewCodeRealm("gno.land/r/evil/x"))
	uassert.AbortsWithMessage(t, cur, "legit: NOT_ALLOWED", pay(id, core.WugnotKey, 5000))
	testing.SetRealm(testing.NewUserRealm(buyer))
	uassert.AbortsWithMessage(t, cur, "legit: UNKNOWN_INVOICE", pay("I99", core.WugnotKey, 5000))
	uassert.AbortsWithMessage(t, cur, "legit: SLIPPAGE", pay(id, core.WugnotKey, 2999))
	uassert.AbortsContains(t, cur, "allowance", pay(id, core.WugnotKey, 5000))

	wugnot.Approve(cross(cur), chain.PackageAddress(self), 5000)
	// refused until the admin allowlists this realm for PayFor
	testing.SetRealm(testing.NewUserRealm(adminAddr))
	registry.AllowIntegrator(cross(cur), self, "PayFor")
	testing.SetRealm(testing.NewUserRealm(buyer))
	PayInvoice(cross(cur), id, core.WugnotKey, 5000, "", 0)
	uassert.Equal(t, int64(3000), wugnot.BalanceOf(bank))
	uassert.Equal(t, int64(7000), wugnot.BalanceOf(buyer), "only the invoice amount is taken")
	uassert.Equal(t, int64(0), wugnot.BalanceOf(chain.PackageAddress(self)))
	uassert.Equal(t, string(buyer), string(core.InvoicePayer(id)))
	uassert.AbortsWithMessage(t, cur, "legit: NOT_OPEN", pay(id, core.WugnotKey, 5000))
}
