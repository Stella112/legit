package core

import (
	"chain"
	"strings"
	"testing"

	"gno.land/p/nt/testutils/v0"
	"gno.land/p/nt/uassert/v0"
	"gno.land/r/g1ktlhgfn5rs6g3knqettqdyufjv3d8f376ful4m/legit/registry/v1"
	"gno.land/r/gnoland/wugnot"
)

// These tests run after core_test.gno and reuse its roles.

var (
	supp     = testutils.TestAddress("supplier")
	kano     = testutils.TestAddress("kano")
	suppBank = testutils.TestAddress("suppbank")
)

func TestCreditLifecycle(cur realm, t *testing.T) {
	testing.SetRealm(testing.NewUserRealm(adminAddr))
	registry.AddIssuer(cross(cur), supp, "Sample Agro Inputs", registry.KindSupplier, "")
	testing.SetRealm(testing.NewUserRealm(supp))
	registry.AddOutlet(cross(cur), kano, "Kano Agro Dealer", "kano", registry.OutletKindOutlet)

	uassert.Equal(t, "score=60|overdue=0|overdueUgnot=0|clones=0|disputes=0|refundRatio=0%|selfDealing=0", Eligibility(kano))

	// only a supplier/maker opens lines, only to outlets
	testing.SetRealm(testing.NewUserRealm(rando))
	uassert.AbortsWithMessage(t, cur, "legit: NOT_ALLOWED", func() { OpenLine(cross(cur), kano, 1000, 500) })
	testing.SetRealm(testing.NewUserRealm(supp))
	uassert.AbortsWithMessage(t, cur, "legit: BAD_BORROWER", func() { OpenLine(cross(cur), rando, 1000, 500) })
	uassert.AbortsWithMessage(t, cur, "legit: BAD_AMOUNT", func() { OpenLine(cross(cur), kano, 0, 500) })
	uassert.AbortsWithMessage(t, cur, "legit: BAD_TERM", func() { OpenLine(cross(cur), kano, 1000, 0) })
	id := OpenLine(cross(cur), kano, 1000, 500)

	// no debt before the borrower accepts, and nobody else can accept
	uassert.AbortsWithMessage(t, cur, "legit: NOT_ACTIVE", func() { Advance(cross(cur), id, 100, h("stock")) })
	uassert.AbortsWithMessage(t, cur, "legit: NOT_ALLOWED", func() { AcceptLine(cross(cur), id) })
	testing.SetRealm(testing.NewUserRealm(kano))
	AcceptLine(cross(cur), id)
	uassert.AbortsWithMessage(t, cur, "legit: NOT_PENDING", func() { AcceptLine(cross(cur), id) })

	// only the lender advances; the limit is enforced
	uassert.AbortsWithMessage(t, cur, "legit: NOT_ALLOWED", func() { Advance(cross(cur), id, 100, h("stock")) })
	testing.SetRealm(testing.NewUserRealm(supp))
	uassert.AbortsWithMessage(t, cur, "legit: OVER_LIMIT", func() { Advance(cross(cur), id, 1001, h("stock")) })
	uassert.AbortsWithMessage(t, cur, "legit: OVER_LIMIT", func() { Advance(cross(cur), id, 1<<62, h("stock")) })
	uassert.AbortsWithMessage(t, cur, "legit: BAD_AMOUNT", func() { Advance(cross(cur), id, -1, h("stock")) })
	adv1 := Advance(cross(cur), id, 600, h("stock1"))
	Advance(cross(cur), id, 400, h("stock2"))
	uassert.AbortsWithMessage(t, cur, "legit: OVER_LIMIT", func() { Advance(cross(cur), id, 1, h("stock")) })
	r, _ := GetReceipt(adv1)
	uassert.Equal(t, KindAdvance, r.Kind)
	uassert.Equal(t, SettleAttested, r.Settlement)

	// repay needs a lender payee
	testing.SetRealm(testing.NewUserRealm(kano))
	deposit(cur, kano, 250)
	uassert.AbortsWithMessage(t, cur, "legit: NO_PAYEE", func() { Repay(cross(cur), id) })
	testing.SetRealm(testing.NewUserRealm(supp))
	BindPayee(cross(cur), suppBank, h("supp-bank"))

	// wrong people and overpayment rejected
	testing.SetRealm(testing.NewUserRealm(rando))
	testing.SetOriginSend(chain.Coins{{"ugnot", 250}})
	uassert.AbortsWithMessage(t, cur, "legit: NOT_ALLOWED", func() { Repay(cross(cur), id) })
	testing.SetRealm(testing.NewUserRealm(kano))
	testing.SetOriginSend(chain.Coins{{"ugnot", 1001}})
	uassert.AbortsWithMessage(t, cur, "legit: WRONG_AMOUNT", func() { Repay(cross(cur), id) })

	// partial, on time: funds reach the lender, balance drops
	testing.SetOriginSend(chain.Coins{{"ugnot", 250}})
	rid := Repay(cross(cur), id)
	uassert.Equal(t, int64(250), bal(suppBank))
	uassert.True(t, strings.Contains(Line(id), "|1000|750|500|active"), Line(id))
	rr, _ := GetReceipt(rid)
	uassert.Equal(t, KindRepayment, rr.Kind)
	uassert.Equal(t, "on time", rr.Label)
	uassert.Equal(t, adv1, rr.Links)

	// past due: overdue advances are visible, then the repayment is late
	testing.SkipHeights(101) // 505s > 500s term
	uassert.True(t, strings.Contains(Eligibility(kano), "|overdue=2|overdueUgnot=750|"), Eligibility(kano))
	uassert.Equal(t, "OVERDUE", RiskFlags(kano))
	testing.SetRealm(testing.NewUserRealm(kano))
	deposit(cur, kano, 750)
	rid2 := Repay(cross(cur), id)
	rr2, _ := GetReceipt(rid2)
	uassert.Equal(t, "late", rr2.Label)
	uassert.Equal(t, int64(1000), bal(suppBank))
	uassert.True(t, strings.Contains(Line(id), "|1000|0|500|active"), Line(id))
	// clean neutral 600, repay 1 of 2, reviews neutral: 300+150+120 = 57
	uassert.Equal(t, "score=57|overdue=0|overdueUgnot=0|clones=0|disputes=0|refundRatio=0%|selfDealing=0", Eligibility(kano))
	uassert.AbortsWithMessage(t, cur, "legit: WRONG_AMOUNT", func() { Repay(cross(cur), id) }) // nothing owed

	// raising the limit needs consent again; lowering does not
	testing.SetRealm(testing.NewUserRealm(rando))
	uassert.AbortsWithMessage(t, cur, "legit: NOT_ALLOWED", func() { SetLimit(cross(cur), id, 5000) })
	uassert.AbortsWithMessage(t, cur, "legit: NOT_ALLOWED", func() { CloseLine(cross(cur), id) })
	testing.SetRealm(testing.NewUserRealm(supp))
	SetLimit(cross(cur), id, 900)
	Advance(cross(cur), id, 100, h("stock3"))
	SetLimit(cross(cur), id, 5000)
	uassert.AbortsWithMessage(t, cur, "legit: NOT_ACTIVE", func() { Advance(cross(cur), id, 1, h("stock")) })

	// a closed line takes no advances but can still be repaid
	CloseLine(cross(cur), id)
	uassert.AbortsWithMessage(t, cur, "legit: NOT_ACTIVE", func() { Advance(cross(cur), id, 1, h("stock")) })
	testing.SetRealm(testing.NewUserRealm(kano))
	deposit(cur, kano, 100)
	Repay(cross(cur), id)
	uassert.Equal(t, 0, countLines(kano))
}

func TestOpenAdvanceCap(cur realm, t *testing.T) {
	testing.SetRealm(testing.NewUserRealm(supp))
	id := OpenLine(cross(cur), kano, 1000, 500)
	testing.SetRealm(testing.NewUserRealm(kano))
	AcceptLine(cross(cur), id)
	testing.SetRealm(testing.NewUserRealm(supp))
	for i := 0; i < maxOpenAdvances; i++ {
		Advance(cross(cur), id, 1, h("s"))
	}
	uassert.AbortsWithMessage(t, cur, "legit: TOO_MANY_ADVANCES", func() { Advance(cross(cur), id, 1, h("s")) })
	testing.SetRealm(testing.NewUserRealm(kano))
	deposit(cur, kano, maxOpenAdvances)
	Repay(cross(cur), id) // one payment clears all of them
	uassert.True(t, strings.Contains(Line(id), "|1000|0|"), Line(id))
}

func TestSelfDealingIsFlagged(cur realm, t *testing.T) {
	// ade and bola are both under the same maker
	testing.SetRealm(testing.NewUserRealm(ade))
	id := CreateInvoice(cross(cur), 700, "N1", "", 100, "goods", "")
	_, _, _, _, _, _, _, before := Stats(ade)
	testing.SetRealm(testing.NewUserRealm(bola))
	deposit(cur, bola, 700)
	Pay(cross(cur), id)
	_, _, _, _, _, _, _, after := Stats(ade)
	uassert.Equal(t, before+1, after)
	uassert.True(t, strings.Contains(RiskFlags(ade), "SELF_DEALING"))
}

// regression (v1 bug): a refunded levy must be payable again
func TestRefundedLevyIsUnpaid(cur realm, t *testing.T) {
	pref := h("stall-refund")
	testing.SetRealm(testing.NewUserRealm(payer))
	deposit(cur, payer, 500000)
	PayLevy(cross(cur), "oshodi", "daily-stall", pref, "D:20261220", coll)
	rid := Paid("oshodi", "daily-stall", pref, "D:20261220")
	last, _ := LastReceipt(payer, "oshodi")
	uassert.Equal(t, rid, last)
	testing.SetRealm(testing.NewUserRealm(coll))
	Correct(cross(cur), rid, h("fixed"))
	cid := Paid("oshodi", "daily-stall", pref, "D:20261220")
	uassert.True(t, cid != rid && cid != "", "paid index follows the correction")
	deposit(cur, coll, 500000)
	Refund(cross(cur), cid)
	uassert.Equal(t, "", Paid("oshodi", "daily-stall", pref, "D:20261220"))
	last, _ = LastReceipt(payer, "oshodi")
	uassert.Equal(t, "", last, "a refunded receipt gives no board access")
	testing.SetRealm(testing.NewUserRealm(payer))
	deposit(cur, payer, 500000)
	PayLevy(cross(cur), "oshodi", "daily-stall", pref, "D:20261220", coll)
	uassert.True(t, Paid("oshodi", "daily-stall", pref, "D:20261220") != "")
}

func TestPayFor(cur realm, t *testing.T) {
	const adapter = "gno.land/r/test/adapter"
	aAddr, coreAddr := chain.PackageAddress(adapter), chain.PackageAddress(pkgPath)
	testing.SetRealm(testing.NewUserRealm(ade))
	id := CreateInvoice(cross(cur), 4000, "N4", "", 100, "goods", "")
	unapproved := CreateInvoice(cross(cur), 4000, "N4", "", 100, "goods", "")

	// fund the adapter with wugnot
	testing.SetRealm(testing.NewUserRealm(payer))
	testing.SetOriginSend(chain.Coins{{"ugnot", 10000}})
	wugnot.Deposit(cross(cur))
	wugnot.Transfer(cross(cur), aAddr, 10000)

	// a user and an unlisted realm are refused
	uassert.AbortsWithMessage(t, cur, "legit: NOT_ALLOWED", func() { PayFor(cross(cur), id, payer) })
	testing.SetRealm(testing.NewCodeRealm(adapter))
	uassert.AbortsWithMessage(t, cur, "legit: NOT_ALLOWED", func() { PayFor(cross(cur), id, payer) })
	// allowlisted for another function only: still refused
	testing.SetRealm(testing.NewUserRealm(adminAddr))
	registry.AllowIntegrator(cross(cur), adapter, "Other")
	testing.SetRealm(testing.NewCodeRealm(adapter))
	uassert.AbortsWithMessage(t, cur, "legit: NOT_ALLOWED", func() { PayFor(cross(cur), id, payer) })
	testing.SetRealm(testing.NewUserRealm(adminAddr))
	registry.AllowIntegrator(cross(cur), adapter, "PayFor")
	testing.SetRealm(testing.NewCodeRealm(adapter))
	// allowlisted but without approving the tokens: aborts, so on-chain nothing is written.
	// (The test runner keeps state after a recovered abort, hence the separate invoice.)
	uassert.AbortsContains(t, cur, "allowance", func() { PayFor(cross(cur), unapproved, payer) })
	wugnot.Approve(cross(cur), coreAddr, 8000)
	before := wugnot.BalanceOf(payee1)
	PayFor(cross(cur), id, payer)
	uassert.Equal(t, before+4000, wugnot.BalanceOf(payee1))
	inv, _ := GetInvoice(id)
	r, _ := GetReceipt(inv.ReceiptID)
	uassert.Equal(t, WugnotKey, r.Denom)
	uassert.Equal(t, adapter, r.Via)
	uassert.Equal(t, string(payer), string(r.PayerAddr))
	uassert.AbortsWithMessage(t, cur, "legit: NOT_OPEN", func() { PayFor(cross(cur), id, payer) })
	// refunded in native GNOT, 1:1
	testing.SetRealm(testing.NewUserRealm(ade))
	deposit(cur, ade, 4000)
	pb := bal(payer)
	Refund(cross(cur), inv.ReceiptID)
	uassert.Equal(t, pb+4000, bal(payer))
}
