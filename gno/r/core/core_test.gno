package core

import (
	"chain"
	"chain/banker"
	"strings"
	"testing"

	"gno.land/p/nt/testutils/v0"
	"gno.land/p/nt/uassert/v0"
	"gno.land/p/g1ktlhgfn5rs6g3knqettqdyufjv3d8f376ful4m/legit/codeproof/v1"
	"gno.land/r/g1ktlhgfn5rs6g3knqettqdyufjv3d8f376ful4m/legit/registry/v1"
)

const pkgPath = "gno.land/r/g1ktlhgfn5rs6g3knqettqdyufjv3d8f376ful4m/legit/core/v1"

var (
	maker   = testutils.TestAddress("maker")
	prov    = testutils.TestAddress("provider")
	regu    = testutils.TestAddress("regulator")
	office  = testutils.TestAddress("office")
	office2 = testutils.TestAddress("office2")
	ade     = testutils.TestAddress("ade")
	bola    = testutils.TestAddress("bola")
	coll    = testutils.TestAddress("collector")
	coll2   = testutils.TestAddress("collector2")
	rando   = testutils.TestAddress("rando")
	payer   = testutils.TestAddress("payer")
	payee1  = testutils.TestAddress("payee1")
	payee2  = testutils.TestAddress("payee2")
	payee3  = testutils.TestAddress("payee3")
	adminAddr = address("g1ktlhgfn5rs6g3knqettqdyufjv3d8f376ful4m")

)

func asUser(a address) { testing.SetRealm(testing.NewUserRealm(a)) } // use only for single calls inside same frame (see note)

// TestA0Setup registers the roles. It must run first (SetRealm only affects the calling
// frame, so this has to be a test function). Admin is "" in the test environment because
// registry.init takes OriginCaller; on-chain it is the deployer.
func TestA0Setup(cur realm, t *testing.T) {
	testing.SetRealm(testing.NewUserRealm(adminAddr))
	registry.AddIssuer(cross(cur), maker, "Sample Pharma Ltd", registry.KindMaker, "")
	registry.AddIssuer(cross(cur), prov, "Sproxil-demo", registry.KindProvider, "")
	registry.AddIssuer(cross(cur), regu, "Sample Regulator", registry.KindRegulator, "")
	registry.AddIssuer(cross(cur), office, "Oshodi Market Office", registry.KindOffice, "oshodi")
	registry.AddIssuer(cross(cur), office2, "Other Office", registry.KindOffice, "other")

	testing.SetRealm(testing.NewUserRealm(maker))
	registry.AddOutlet(cross(cur), ade, "Ade Pharmacy", "oshodi", registry.OutletKindOutlet)
	registry.AddOutlet(cross(cur), bola, "Bola Chemists", "oshodi", registry.OutletKindOutlet)
	testing.SetRealm(testing.NewUserRealm(office))
	registry.AddOutlet(cross(cur), coll, "Collector 1", "oshodi", registry.OutletKindCollector)
	registry.AddOutlet(cross(cur), coll2, "Collector 2", "oshodi", registry.OutletKindCollector)
	uassert.True(t, registry.IsOutlet(ade) && registry.IsCollector(coll, "oshodi"))
}

func h(s string) string { return codeproof.HashCode(s) }

func bal(a address) int64 {
	return banker.NewReadonlyBanker().GetCoins(a).AmountOf("ugnot")
}

// deposit simulates the -send envelope landing on the realm (from -> realm) and sets OriginSend.
func deposit(cur realm, from address, amt int64) {
	c := chain.Coins{{"ugnot", amt}}
	testing.IssueCoins(from, c)
	testing.SetOriginSend(c)
	banker.NewBanker(banker.BankerTypeRealmSend, cur).SendCoins(from, chain.PackageAddress(pkgPath), c)
}

func vecOf(batch string, i int) vec {
	for _, v := range vectors {
		if v.batch == batch && v.index == i {
			return v
		}
	}
	panic("no vector")
}

func regBatch(cur realm, id string, expiry int) {
	v := vecOf("VEC-7", 0)
	testing.SetRealm(testing.NewUserRealm(maker))
	RegisterBatch(cross(cur), id, "medicine", "Amoxicillin 500mg", prov, expiry, v.root, 7)
}

// VEC-7's leaf hashes are bound to batchID "VEC-7", so the live batch must use that id.

func TestGoodsFlow(cur realm, t *testing.T) {
	v0, v1, v2 := vecOf("VEC-7", 0), vecOf("VEC-7", 1), vecOf("VEC-7", 2)

	// auth + validation on RegisterBatch
	testing.SetRealm(testing.NewUserRealm(rando))
	uassert.AbortsWithMessage(t, cur, "legit: NOT_ALLOWED", func() {
		RegisterBatch(cross(cur), "VEC-7", "medicine", "X", prov, 20991231, v0.root, 7)
	})
	testing.SetRealm(testing.NewUserRealm(maker))
	uassert.AbortsWithMessage(t, cur, "legit: BAD_PROVIDER", func() {
		RegisterBatch(cross(cur), "VEC-7", "medicine", "X", rando, 20991231, v0.root, 7)
	})
	uassert.AbortsWithMessage(t, cur, "legit: BAD_BATCH_ID", func() {
		RegisterBatch(cross(cur), "A|B", "medicine", "X", prov, 20991231, v0.root, 7)
	})
	uassert.AbortsWithMessage(t, cur, "legit: BAD_ROOT", func() {
		RegisterBatch(cross(cur), "VEC-7", "medicine", "X", prov, 20991231, "abcd", 7)
	})
	uassert.AbortsWithMessage(t, cur, "legit: BAD_DATE", func() {
		RegisterBatch(cross(cur), "VEC-7", "medicine", "X", prov, 20991399, v0.root, 7)
	})
	uassert.AbortsWithMessage(t, cur, "legit: BAD_COUNT", func() {
		RegisterBatch(cross(cur), "VEC-7", "medicine", "X", prov, 20991231, v0.root, 0)
	})
	RegisterBatch(cross(cur), "VEC-7", "medicine", "Amoxicillin 500mg", prov, 20991231, v0.root, 7)
	uassert.AbortsWithMessage(t, cur, "legit: EXISTS", func() {
		RegisterBatch(cross(cur), "VEC-7", "medicine", "X", prov, 20991231, v0.root, 7)
	})

	// CheckHash statuses
	uassert.Equal(t, "UNKNOWN_BATCH", CheckHash("NOPE", 0, v0.h, v0.proof, ""))
	uassert.Equal(t, "BAD_CODE", CheckHash("VEC-7", 0, v1.h, v0.proof, ""))
	uassert.Equal(t, "BAD_CODE", CheckHash("VEC-7", 99, v0.h, v0.proof, ""))
	uassert.Equal(t, "WRONG_PROVIDER", CheckHash("VEC-7", 0, v0.h, v0.proof, "mPedigree-demo"))
	uassert.Equal(t, "VERIFIED_CODE_UNSOLD", CheckHash("VEC-7", 0, v0.h, v0.proof, "Sproxil-demo"))
	uassert.Equal(t, "VERIFIED_CODE_UNSOLD", CheckHash("VEC-7", 0, v0.h, v0.proof, ""))

	// Sell: non-outlet rejected, bad proof rejected, then sold
	testing.SetRealm(testing.NewUserRealm(rando))
	uassert.AbortsWithMessage(t, cur, "legit: NOT_ALLOWED", func() { Sell(cross(cur), "VEC-7", 0, v0.h, v0.proof) })
	testing.SetRealm(testing.NewUserRealm(ade))
	uassert.AbortsWithMessage(t, cur, "legit: BAD_PROOF", func() { Sell(cross(cur), "VEC-7", 0, v0.h, v1.proof) })
	uassert.AbortsWithMessage(t, cur, "legit: BAD_PROOF", func() { Sell(cross(cur), "VEC-7", 1, v0.h, v0.proof) })
	uassert.AbortsWithMessage(t, cur, "legit: UNKNOWN_BATCH", func() { Sell(cross(cur), "NOPE", 0, v0.h, v0.proof) })
	uassert.AbortsWithMessage(t, cur, "legit: BAD_INDEX", func() { Sell(cross(cur), "VEC-7", 7, v0.h, v0.proof) })
	before := ReceiptCount()
	uassert.Equal(t, "SOLD", Sell(cross(cur), "VEC-7", 0, v0.h, v0.proof))
	uassert.Equal(t, before+1, ReceiptCount())
	uassert.Equal(t, "VERIFIED_SALE|Ade Pharmacy|"+strings.Split(CheckHash("VEC-7", 0, v0.h, v0.proof, ""), "|")[2], CheckHash("VEC-7", 0, v0.h, v0.proof, ""))
	uassert.Equal(t, v0.h, SoldCodeHash("VEC-7", 0))
	uassert.Equal(t, string(ade), string(SoldBy("VEC-7", 0)))
	r, ok := GetReceipt("R" + itoa(before+1))
	uassert.True(t, ok)
	uassert.Equal(t, KindPurchase, r.Kind)
	uassert.Equal(t, SettleAttested, r.Settlement)
	uassert.Equal(t, h("VEC-7|0"), r.Ref)
	uassert.True(t, !strings.Contains(r.Ref, "VEC") && len(r.Ref) == 64, "ref must be hashed")
	uassert.Equal(t, "", r.PayerAddr.String()) // attested: no payer

	// duplicate sale at another outlet = clone evidence (not a panic)
	testing.SetRealm(testing.NewUserRealm(bola))
	uassert.Equal(t, "CLONE", Sell(cross(cur), "VEC-7", 0, v0.h, v0.proof))
	uassert.Equal(t, "SUSPECTED_CLONE|1", CheckHash("VEC-7", 0, v0.h, v0.proof, ""))
	uassert.True(t, strings.Contains(CloneLog("VEC-7", 0), string(bola)))
	uassert.Equal(t, "sold=1|clones=1", OutletStats(ade))
	uassert.Equal(t, "sold=0|clones=1", OutletStats(bola))
	uassert.Equal(t, "CLONE", Sell(cross(cur), "VEC-7", 0, v0.h, v0.proof))
	uassert.Equal(t, "SUSPECTED_CLONE|2", CheckHash("VEC-7", 0, v0.h, v0.proof, ""))

	// recall by stranger rejected; by regulator; unrecall
	testing.SetRealm(testing.NewUserRealm(rando))
	uassert.AbortsWithMessage(t, cur, "legit: NOT_ALLOWED", func() { Recall(cross(cur), "VEC-7", "CONTAMINATION") })
	testing.SetRealm(testing.NewUserRealm(ade)) // an outlet is not a maker/regulator
	uassert.AbortsWithMessage(t, cur, "legit: NOT_ALLOWED", func() { Recall(cross(cur), "VEC-7", "CONTAMINATION") })
	testing.SetRealm(testing.NewUserRealm(regu))
	uassert.AbortsWithMessage(t, cur, "legit: BAD_REASON", func() { Recall(cross(cur), "VEC-7", "bad reason!") })
	Recall(cross(cur), "VEC-7", "CONTAMINATION")
	uassert.Equal(t, "RECALLED|CONTAMINATION", CheckHash("VEC-7", 1, v1.h, v1.proof, ""))
	// recalled batch cannot be sold; recall outranks clone status
	testing.SetRealm(testing.NewUserRealm(ade))
	uassert.AbortsWithMessage(t, cur, "legit: RECALLED", func() { Sell(cross(cur), "VEC-7", 2, v2.h, v2.proof) })
	uassert.Equal(t, "RECALLED|CONTAMINATION", CheckHash("VEC-7", 0, v0.h, v0.proof, ""))
	// wrong provider outranks recall
	uassert.Equal(t, "WRONG_PROVIDER", CheckHash("VEC-7", 0, v0.h, v0.proof, "other"))
	testing.SetRealm(testing.NewUserRealm(maker))
	Unrecall(cross(cur), "VEC-7")
	uassert.Equal(t, "SUSPECTED_CLONE|2", CheckHash("VEC-7", 0, v0.h, v0.proof, ""))
	Recall(cross(cur), "VEC-7", "LABEL_ERROR") // by the batch maker
	Unrecall(cross(cur), "VEC-7")

	// CorrectBatch: maker only, logged
	testing.SetRealm(testing.NewUserRealm(rando))
	uassert.AbortsWithMessage(t, cur, "legit: NOT_ALLOWED", func() { CorrectBatch(cross(cur), "VEC-7", "expiry", "20991230") })
	testing.SetRealm(testing.NewUserRealm(maker))
	uassert.AbortsWithMessage(t, cur, "legit: BAD_FIELD", func() { CorrectBatch(cross(cur), "VEC-7", "root", "x") })
	uassert.AbortsWithMessage(t, cur, "legit: BAD_DATE", func() { CorrectBatch(cross(cur), "VEC-7", "expiry", "abc") })
	uassert.AbortsWithMessage(t, cur, "legit: BAD_PROVIDER", func() { CorrectBatch(cross(cur), "VEC-7", "provider", string(rando)) })
	CorrectBatch(cross(cur), "VEC-7", "expiry", "20991230")
	log := Corrections("VEC-7")
	uassert.True(t, strings.Contains(log, "field=expiry|old=20991231|new=20991230"), log)

	// expiry: set the batch to a past date
	CorrectBatch(cross(cur), "VEC-7", "expiry", "20080101")
	uassert.Equal(t, "EXPIRED", CheckHash("VEC-7", 1, v1.h, v1.proof, ""))
	testing.SetRealm(testing.NewUserRealm(ade))
	uassert.AbortsWithMessage(t, cur, "legit: EXPIRED", func() { Sell(cross(cur), "VEC-7", 1, v1.h, v1.proof) })
	testing.SetRealm(testing.NewUserRealm(maker))
	CorrectBatch(cross(cur), "VEC-7", "expiry", "20991231")
	uassert.Equal(t, "VERIFIED_CODE_UNSOLD", CheckHash("VEC-7", 1, v1.h, v1.proof, ""))

	// revoked outlet cannot sell
	testing.SetRealm(testing.NewUserRealm(adminAddr))
	registry.SetOutletActive(cross(cur), bola, false)
	testing.SetRealm(testing.NewUserRealm(bola))
	uassert.AbortsWithMessage(t, cur, "legit: NOT_ALLOWED", func() { Sell(cross(cur), "VEC-7", 1, v1.h, v1.proof) })
	testing.SetRealm(testing.NewUserRealm(adminAddr))
	registry.SetOutletActive(cross(cur), bola, true)

	// Render must never show pack-level data
	out := Render("batch/VEC-7")
	uassert.True(t, strings.Contains(out, "does not prove the product's physical quality"))
	uassert.False(t, strings.Contains(out, v0.h))
}

func itoa(n int) string { return strings.TrimSpace(strings.Join([]string{intStr(n)}, "")) }
func intStr(n int) string {
	if n == 0 {
		return "0"
	}
	s := ""
	for n > 0 {
		s = string(rune('0'+n%10)) + s
		n /= 10
	}
	return s
}

func TestLevyFlow(cur realm, t *testing.T) {
	pref := h("stall-17")
	// wrong office / wrong zone rejected
	testing.SetRealm(testing.NewUserRealm(office2))
	uassert.AbortsWithMessage(t, cur, "legit: NOT_ALLOWED", func() {
		ApproveLevy(cross(cur), "oshodi", "daily-stall", "Daily stall levy", 500000, "N500", "D")
	})
	testing.SetRealm(testing.NewUserRealm(rando))
	uassert.AbortsWithMessage(t, cur, "legit: NOT_ALLOWED", func() {
		ApproveLevy(cross(cur), "oshodi", "daily-stall", "Daily stall levy", 500000, "N500", "D")
	})
	testing.SetRealm(testing.NewUserRealm(office))
	uassert.AbortsWithMessage(t, cur, "legit: BAD_AMOUNT", func() {
		ApproveLevy(cross(cur), "oshodi", "daily-stall", "Daily stall levy", 0, "N500", "D")
	})
	uassert.AbortsWithMessage(t, cur, "legit: BAD_PERIOD", func() {
		ApproveLevy(cross(cur), "oshodi", "daily-stall", "Daily stall levy", 500000, "N500", "Y")
	})
	ApproveLevy(cross(cur), "oshodi", "daily-stall", "Daily stall levy", 500000, "N500", "D")
	uassert.AbortsWithMessage(t, cur, "legit: EXISTS", func() {
		ApproveLevy(cross(cur), "oshodi", "daily-stall", "Other", 1, "N1", "D")
	})
	uassert.True(t, IsApproved("oshodi", "Daily stall levy"))
	uassert.False(t, IsApproved("oshodi", "Fake levy"))
	uassert.False(t, IsApproved("other", "Daily stall levy"))

	// cash: unauthorised collector rejected, bad input rejected
	testing.SetRealm(testing.NewUserRealm(rando))
	uassert.AbortsWithMessage(t, cur, "legit: NOT_ALLOWED", func() {
		RecordCash(cross(cur), "oshodi", "daily-stall", pref, "D:20261215", h("c1"))
	})
	testing.SetRealm(testing.NewUserRealm(coll))
	uassert.AbortsWithMessage(t, cur, "legit: UNKNOWN_LEVY", func() { RecordCash(cross(cur), "oshodi", "nope", pref, "D:20261215", h("c1")) })
	uassert.AbortsWithMessage(t, cur, "legit: BAD_PAYER_REF", func() { RecordCash(cross(cur), "oshodi", "daily-stall", "stall-17", "D:20261215", h("c1")) })
	uassert.AbortsWithMessage(t, cur, "legit: BAD_PERIOD_KEY", func() { RecordCash(cross(cur), "oshodi", "daily-stall", pref, "W:202650", h("c1")) })
	uassert.AbortsWithMessage(t, cur, "legit: BAD_PERIOD_KEY", func() { RecordCash(cross(cur), "oshodi", "daily-stall", pref, "D:20261340", h("c1")) })
	uassert.AbortsWithMessage(t, cur, "legit: BAD_CODE_HASH", func() { RecordCash(cross(cur), "oshodi", "daily-stall", pref, "D:20261215", "zz") })
	n := ReceiptCount()
	RecordCash(cross(cur), "oshodi", "daily-stall", pref, "D:20261215", h("c1"))
	rid := Paid("oshodi", "daily-stall", pref, "D:20261215")
	uassert.Equal(t, "R"+itoa(n+1), rid)
	rc, _ := GetReceipt(rid)
	uassert.Equal(t, SettleAttested, rc.Settlement)
	uassert.Equal(t, h("c1"), rc.CodeHash)
	uassert.Equal(t, "N500", rc.Label)
	// double payment via cash
	uassert.AbortsWithMessage(t, cur, "legit: ALREADY_PAID|"+rid, func() {
		RecordCash(cross(cur), "oshodi", "daily-stall", pref, "D:20261215", h("c2"))
	})
	// another day is fine
	RecordCash(cross(cur), "oshodi", "daily-stall", pref, "D:20261216", h("c3"))

	// on-chain payment: needs the collector's payee
	testing.SetRealm(testing.NewUserRealm(payer))
	deposit(cur, payer, 500000)
	uassert.AbortsWithMessage(t, cur, "legit: NO_PAYEE", func() {
		PayLevy(cross(cur), "oshodi", "daily-stall", pref, "D:20261217", coll)
	})
	testing.SetRealm(testing.NewUserRealm(coll))
	BindPayee(cross(cur), payee1, h("bank-coll"))

	testing.SetRealm(testing.NewUserRealm(payer))
	// wrong amount rejected (and nothing moves)
	testing.SetOriginSend(chain.Coins{{"ugnot", 499999}})
	uassert.AbortsWithMessage(t, cur, "legit: WRONG_AMOUNT", func() {
		PayLevy(cross(cur), "oshodi", "daily-stall", pref, "D:20261217", coll)
	})
	testing.SetOriginSend(chain.Coins{{"ugnot", 500000}, {"other", 1}})
	uassert.AbortsWithMessage(t, cur, "legit: WRONG_AMOUNT", func() {
		PayLevy(cross(cur), "oshodi", "daily-stall", pref, "D:20261217", coll)
	})
	testing.SetOriginSend(chain.Coins{{"ugnot", 500000}})
	// unauthorised collector address rejected
	uassert.AbortsWithMessage(t, cur, "legit: BAD_COLLECTOR", func() {
		PayLevy(cross(cur), "oshodi", "daily-stall", pref, "D:20261217", rando)
	})
	uassert.AbortsWithMessage(t, cur, "legit: BAD_COLLECTOR", func() {
		PayLevy(cross(cur), "other", "daily-stall", pref, "D:20261217", coll)
	})
	// payment through a code realm (intermediary) rejected: IsUserCall guard
	testing.SetRealm(testing.NewCodeRealm("gno.land/r/evil/wrapper"))
	uassert.AbortsWithMessage(t, cur, "legit: NOT_ALLOWED", func() {
		PayLevy(cross(cur), "oshodi", "daily-stall", pref, "D:20261217", coll)
	})
	testing.SetRealm(testing.NewUserRealm(payer))

	before := bal(payee1)
	PayLevy(cross(cur), "oshodi", "daily-stall", pref, "D:20261217", coll)
	uassert.Equal(t, before+500000, bal(payee1), "funds must reach the payee")
	rid2 := Paid("oshodi", "daily-stall", pref, "D:20261217")
	rc2, _ := GetReceipt(rid2)
	uassert.Equal(t, SettleOnchain, rc2.Settlement)
	uassert.Equal(t, string(payer), string(rc2.PayerAddr))
	uassert.Equal(t, string(coll), string(rc2.Issuer))
	// double payment blocked before any transfer
	deposit(cur, payer, 500000)
	pb := bal(payee1)
	uassert.AbortsWithMessage(t, cur, "legit: ALREADY_PAID|"+rid2, func() {
		PayLevy(cross(cur), "oshodi", "daily-stall", pref, "D:20261217", coll)
	})
	uassert.Equal(t, pb, bal(payee1))
	// cash after on-chain: blocked
	testing.SetRealm(testing.NewUserRealm(coll))
	uassert.AbortsWithMessage(t, cur, "legit: ALREADY_PAID|"+rid2, func() {
		RecordCash(cross(cur), "oshodi", "daily-stall", pref, "D:20261217", h("c4"))
	})
	// on-chain after cash: blocked
	testing.SetRealm(testing.NewUserRealm(payer))
	uassert.AbortsWithMessage(t, cur, "legit: ALREADY_PAID|"+rid, func() {
		PayLevy(cross(cur), "oshodi", "daily-stall", pref, "D:20261215", coll)
	})
	uassert.True(t, strings.Contains(Render("levies/oshodi"), "Daily stall levy"))
	uassert.Equal(t, "404", Render("levies/none"))
}

func TestPayeeLifecycle(cur realm, t *testing.T) {
	// coll2 has no payee yet
	uassert.Equal(t, "UNKNOWN", VerifyPayee(coll2, h("b")))
	uassert.Equal(t, "", string(PayeeOf(coll2)))
	testing.SetRealm(testing.NewUserRealm(rando))
	uassert.AbortsWithMessage(t, cur, "legit: NOT_ALLOWED", func() { BindPayee(cross(cur), payee2, h("b")) })
	testing.SetRealm(testing.NewUserRealm(coll2))
	uassert.AbortsWithMessage(t, cur, "legit: BAD_INPUT", func() { BindPayee(cross(cur), payee2, "short") })
	BindPayee(cross(cur), payee2, h("bank2"))
	uassert.AbortsWithMessage(t, cur, "legit: EXISTS", func() { BindPayee(cross(cur), payee3, h("x")) }) // first time only
	uassert.Equal(t, string(payee2), string(PayeeOf(coll2)))
	uassert.Equal(t, "MATCH", VerifyPayee(coll2, h("bank2")))
	uassert.Equal(t, "NO_MATCH", VerifyPayee(coll2, h("other")))

	// finalize without a proposal
	uassert.AbortsWithMessage(t, cur, "legit: NO_PENDING", func() { FinalizePayee(cross(cur)) })
	testing.SkipHeights(10)
	ProposePayee(cross(cur), payee3, h("bank3"))
	// pending payee is NOT used
	uassert.Equal(t, string(payee2), string(PayeeOf(coll2)))
	uassert.Equal(t, "CHANGED_PENDING", VerifyPayee(coll2, h("bank2")))
	// finalize before approval rejected
	uassert.AbortsWithMessage(t, cur, "legit: NOT_APPROVED", func() { FinalizePayee(cross(cur)) })
	// approval only by the subject's issuer
	testing.SetRealm(testing.NewUserRealm(rando))
	uassert.AbortsWithMessage(t, cur, "legit: NOT_ALLOWED", func() { ApprovePayee(cross(cur), coll2) })
	testing.SetRealm(testing.NewUserRealm(coll2)) // self-approval
	uassert.AbortsWithMessage(t, cur, "legit: NOT_ALLOWED", func() { ApprovePayee(cross(cur), coll2) })
	testing.SetRealm(testing.NewUserRealm(office2)) // other office
	uassert.AbortsWithMessage(t, cur, "legit: NOT_ALLOWED", func() { ApprovePayee(cross(cur), coll2) })
	testing.SetRealm(testing.NewUserRealm(office))
	ApprovePayee(cross(cur), coll2)
	// approved but cooling not elapsed
	testing.SetRealm(testing.NewUserRealm(coll2))
	uassert.AbortsWithMessage(t, cur, "legit: COOLING", func() { FinalizePayee(cross(cur)) })
	testing.SkipHeights(CoolingSeconds/5 - 1) // test blocks are 5s apart
	uassert.AbortsWithMessage(t, cur, "legit: COOLING", func() { FinalizePayee(cross(cur)) })
	testing.SkipHeights(1)
	// only the subject can finalize
	testing.SetRealm(testing.NewUserRealm(office))
	uassert.AbortsWithMessage(t, cur, "legit: NO_PENDING", func() { FinalizePayee(cross(cur)) })
	testing.SetRealm(testing.NewUserRealm(coll2))
	FinalizePayee(cross(cur))
	uassert.Equal(t, string(payee3), string(PayeeOf(coll2)))
	uassert.Equal(t, "MATCH", VerifyPayee(coll2, h("bank3")))
	uassert.Equal(t, "NO_MATCH", VerifyPayee(coll2, h("bank2")))

	// revoked subject: no payee, REVOKED
	testing.SetRealm(testing.NewUserRealm(office))
	registry.SetOutletActive(cross(cur), coll2, false)
	uassert.Equal(t, "", string(PayeeOf(coll2)))
	uassert.Equal(t, "REVOKED", VerifyPayee(coll2, h("bank3")))
	registry.SetOutletActive(cross(cur), coll2, true)
	uassert.Equal(t, "MATCH", VerifyPayee(coll2, h("bank3")))
}

func TestIssuerPayeeNeedsAdminApproval(cur realm, t *testing.T) {
	testing.SetRealm(testing.NewUserRealm(office2))
	BindPayee(cross(cur), payee1, h("office-bank"))
	ProposePayee(cross(cur), payee2, h("office-bank2"))
	uassert.AbortsWithMessage(t, cur, "legit: NOT_ALLOWED", func() { ApprovePayee(cross(cur), office2) }) // no self-approval
	testing.SetRealm(testing.NewUserRealm(office))
	uassert.AbortsWithMessage(t, cur, "legit: NOT_ALLOWED", func() { ApprovePayee(cross(cur), office2) })
	testing.SetRealm(testing.NewUserRealm(adminAddr))
	ApprovePayee(cross(cur), office2)
}

func TestInvoicePayRefund(cur realm, t *testing.T) {
	// ade needs a payee to invoice
	testing.SetRealm(testing.NewUserRealm(ade))
	uassert.AbortsWithMessage(t, cur, "legit: NOT_ALLOWED", func() {
		CreateInvoice(cross(cur), 1000000, "N1000", h("p"), 100, "goods", h("r"))
	})
	BindPayee(cross(cur), payee1, h("ade-bank"))
	uassert.AbortsWithMessage(t, cur, "legit: BAD_AMOUNT", func() { CreateInvoice(cross(cur), 0, "N1", h("p"), 100, "goods", "") })
	uassert.AbortsWithMessage(t, cur, "legit: BAD_TTL", func() { CreateInvoice(cross(cur), 10, "N1", h("p"), 0, "goods", "") })
	uassert.AbortsWithMessage(t, cur, "legit: BAD_HASH", func() { CreateInvoice(cross(cur), 10, "N1", "nothex", 10, "goods", "") })
	uassert.AbortsWithMessage(t, cur, "legit: BAD_INPUT", func() { CreateInvoice(cross(cur), 10, "N1", h("p"), 10, "bad kind", "") })
	id := CreateInvoice(cross(cur), 1000000, "N1000", h("purpose"), 100, "goods", h("ref"))
	uassert.True(t, strings.Contains(Render("invoice/"+id), "Ade Pharmacy"))

	// wrong amount, intermediary realm, and the exact payment
	testing.SetRealm(testing.NewUserRealm(payer))
	deposit(cur, payer, 999999)
	uassert.AbortsWithMessage(t, cur, "legit: WRONG_AMOUNT", func() { Pay(cross(cur), id) })
	deposit(cur, payer, 1000000)
	testing.SetRealm(testing.NewCodeRealm("gno.land/r/evil/wrapper"))
	uassert.AbortsWithMessage(t, cur, "legit: NOT_ALLOWED", func() { Pay(cross(cur), id) })
	testing.SetRealm(testing.NewUserRealm(payer))
	uassert.AbortsWithMessage(t, cur, "legit: UNKNOWN_INVOICE", func() { Pay(cross(cur), "I9999") })
	b0 := bal(payee1)
	Pay(cross(cur), id)
	uassert.Equal(t, b0+1000000, bal(payee1), "funds must reach the payee")
	uassert.Equal(t, string(payer), string(InvoicePayer(id)))
	inv, _ := GetInvoice(id)
	uassert.Equal(t, InvPaid, inv.Status)
	rid := inv.ReceiptID
	rc, _ := GetReceipt(rid)
	uassert.Equal(t, KindInvoice, rc.Kind)
	uassert.Equal(t, SettleOnchain, rc.Settlement)
	uassert.Equal(t, h("purpose"), rc.PurposeHash)
	// double payment rejected, no transfer
	deposit(cur, payer, 1000000)
	b1 := bal(payee1)
	uassert.AbortsWithMessage(t, cur, "legit: NOT_OPEN", func() { Pay(cross(cur), id) })
	uassert.Equal(t, b1, bal(payee1))

	// dispute: payer only, once; receipt fields otherwise untouched
	testing.SetRealm(testing.NewUserRealm(rando))
	uassert.AbortsWithMessage(t, cur, "legit: NOT_ALLOWED", func() { Dispute(cross(cur), rid, h("why")) })
	testing.SetRealm(testing.NewUserRealm(payer))
	uassert.AbortsWithMessage(t, cur, "legit: BAD_HASH", func() { Dispute(cross(cur), rid, "why") })
	Dispute(cross(cur), rid, h("why"))
	rc2, _ := GetReceipt(rid)
	uassert.Equal(t, StatusDisputed, rc2.Status)
	uassert.Equal(t, rc.Amount, rc2.Amount)
	uassert.Equal(t, rc.PurposeHash, rc2.PurposeHash)
	uassert.True(t, strings.HasPrefix(DisputeOf(rid), string(payer)+"|"+h("why")))
	uassert.AbortsWithMessage(t, cur, "legit: NOT_DISPUTABLE", func() { Dispute(cross(cur), rid, h("again")) })

	// refund: only the issuer, exact amount, linked
	testing.SetRealm(testing.NewUserRealm(rando))
	uassert.AbortsWithMessage(t, cur, "legit: NOT_ALLOWED", func() { Refund(cross(cur), rid) })
	testing.SetRealm(testing.NewUserRealm(ade))
	deposit(cur, ade, 1000000)
	testing.SetOriginSend(chain.Coins{{"ugnot", 999}})
	uassert.AbortsWithMessage(t, cur, "legit: WRONG_AMOUNT", func() { Refund(cross(cur), rid) })
	testing.SetOriginSend(chain.Coins{{"ugnot", 1000000}})
	pb := bal(payer)
	Refund(cross(cur), rid)
	uassert.Equal(t, pb+1000000, bal(payer))
	uassert.Equal(t, StatusRefunded, ReceiptStatus(rid))
	last, _ := GetReceipt("R" + itoa(ReceiptCount()))
	uassert.Equal(t, KindRefund, last.Kind)
	uassert.Equal(t, rid, last.Links)
	// cannot refund twice
	deposit(cur, ade, 1000000)
	uassert.AbortsWithMessage(t, cur, "legit: NOT_REFUNDABLE", func() { Refund(cross(cur), rid) })
	uassert.Equal(t, "UNKNOWN", ReceiptStatus("R99999"))
	uassert.Equal(t, "UNKNOWN", ReceiptStatus("junk"))
}

func TestCorrectionAndExpiryAndCancel(cur realm, t *testing.T) {
	testing.SetRealm(testing.NewUserRealm(bola))
	BindPayee(cross(cur), payee2, h("bola-bank"))
	id := CreateInvoice(cross(cur), 5000, "N5", h("p1"), 10, "goods", "")
	id2 := CreateInvoice(cross(cur), 5000, "N5", h("p1"), 10, "goods", "")
	// cancel: issuer only
	testing.SetRealm(testing.NewUserRealm(rando))
	uassert.AbortsWithMessage(t, cur, "legit: NOT_ALLOWED", func() { Cancel(cross(cur), id2) })
	testing.SetRealm(testing.NewUserRealm(bola))
	Cancel(cross(cur), id2)
	uassert.AbortsWithMessage(t, cur, "legit: NOT_OPEN", func() { Cancel(cross(cur), id2) })
	testing.SetRealm(testing.NewUserRealm(payer))
	deposit(cur, payer, 5000)
	uassert.AbortsWithMessage(t, cur, "legit: NOT_OPEN", func() { Pay(cross(cur), id2) })

	// expiry: pay after ttl rejected
	testing.SkipHeights(11)
	uassert.AbortsWithMessage(t, cur, "legit: EXPIRED", func() { Pay(cross(cur), id) })

	// correction on a fresh paid invoice
	testing.SetRealm(testing.NewUserRealm(bola))
	id3 := CreateInvoice(cross(cur), 5000, "N5", h("old"), 10, "goods", "")
	testing.SetRealm(testing.NewUserRealm(payer))
	deposit(cur, payer, 5000)
	Pay(cross(cur), id3)
	inv, _ := GetInvoice(id3)
	orig := inv.ReceiptID
	testing.SetRealm(testing.NewUserRealm(rando))
	uassert.AbortsWithMessage(t, cur, "legit: NOT_ALLOWED", func() { Correct(cross(cur), orig, h("new")) })
	testing.SetRealm(testing.NewUserRealm(bola))
	uassert.AbortsWithMessage(t, cur, "legit: BAD_HASH", func() { Correct(cross(cur), orig, "new") })
	Correct(cross(cur), orig, h("new"))
	o, _ := GetReceipt(orig)
	uassert.Equal(t, StatusCorrected, o.Status)
	uassert.Equal(t, h("old"), o.PurposeHash, "original purpose never overwritten")
	c, _ := GetReceipt("R" + itoa(ReceiptCount()))
	uassert.Equal(t, KindCorrection, c.Kind)
	uassert.Equal(t, orig, c.Links)
	uassert.Equal(t, h("new"), c.PurposeHash)
	uassert.AbortsWithMessage(t, cur, "legit: NOT_CORRECTABLE", func() { Correct(cross(cur), orig, h("again")) })
	uassert.AbortsWithMessage(t, cur, "legit: NOT_CORRECTABLE", func() { Correct(cross(cur), c.ID, h("again")) })
	// regression (v1 bug): a corrected payment must still be refundable, through its correction
	deposit(cur, bola, 5000)
	b := bal(payer)
	Refund(cross(cur), c.ID)
	uassert.Equal(t, b+5000, bal(payer))
	uassert.AbortsWithMessage(t, cur, "legit: NOT_REFUNDABLE", func() { Refund(cross(cur), orig) })
}

func TestRevokedIssuerCannotInvoiceOrBePaid(cur realm, t *testing.T) {
	testing.SetRealm(testing.NewUserRealm(ade))
	id := CreateInvoice(cross(cur), 7000, "N7", h("q"), 100, "goods", "")
	testing.SetRealm(testing.NewUserRealm(adminAddr))
	registry.SetIssuerActive(cross(cur), maker, false) // ade's issuer
	testing.SetRealm(testing.NewUserRealm(ade))
	uassert.AbortsWithMessage(t, cur, "legit: NOT_ALLOWED", func() { CreateInvoice(cross(cur), 7000, "N7", h("q"), 100, "goods", "") })
	testing.SetRealm(testing.NewUserRealm(payer))
	deposit(cur, payer, 7000)
	uassert.AbortsWithMessage(t, cur, "legit: ISSUER_INACTIVE", func() { Pay(cross(cur), id) })
	testing.SetRealm(testing.NewUserRealm(adminAddr))
	registry.SetIssuerActive(cross(cur), maker, true)
}

func TestReadsAndRender(cur realm, t *testing.T) {
	uassert.True(t, ReceiptCount() > 0)
	for _, p := range []string{"", "receipt/R1", "batch/VEC-7", "levies/oshodi", "recalls"} {
		uassert.True(t, len(Render(p)) > 10, "route "+p)
	}
	uassert.Equal(t, "404", Render("receipt/R999999"))
	uassert.Equal(t, "404", Render("invoice/zzz"))
	uassert.Equal(t, "404", Render("nope"))
	ids := ReceiptsByIssuer(ade, 0)
	uassert.True(t, ids != "")
	uassert.Equal(t, "", ReceiptsByIssuer(ade, 99))
	uassert.True(t, strings.Contains(IssuerTotals(ade), "count="))
	// privacy: purchase receipts render without product or batch names
	out := Render("receipt/R1")
	uassert.False(t, strings.Contains(out, "VEC-7") || strings.Contains(out, "Amoxicillin"))
	uassert.True(t, strings.Contains(out, "- amount: none recorded (this receipt records a sale, not a payment)"), out)
	// the naira label is shown next to the GNOT amount
	uassert.Equal(t, "0", gnot(0))
	uassert.Equal(t, "0.05", gnot(50000))
	uassert.Equal(t, "1.000001", gnot(1000001))
	uassert.Equal(t, "12", gnot(12000000))
	uassert.True(t, strings.Contains(Render("invoice/I1"), " GNOT** ("), Render("invoice/I1"))
	uassert.True(t, strings.Contains(amountText(Receipt{Denom: "ugnot", Amount: 50000, Label: "N500"}), "**N500** · **0.05 GNOT**"))
	uassert.Equal(t, "**N500** (NGN, entered by the issuer)", amountText(Receipt{Denom: "NGN", Label: "N500"}))
}

func TestReceiptEncoding(cur realm, t *testing.T) {
	r := Receipt{ID: "R9", Kind: KindLevy, Settlement: SettleOnchain, Issuer: "a", PayerAddr: "b", PayerRef: "c",
		Amount: 9223372036854775807, Denom: "ugnot", Label: "N500", PurposeHash: "d", Ref: "e|f|D:20261215", Zone: "oshodi",
		Height: 7, Status: StatusValid, Links: "R1", CodeHash: "g", Time: 1766000000, Via: "gno.land/r/x"}
	uassert.True(t, decode(encode(r)) == r)
	uassert.True(t, decode(encode(Receipt{})) == Receipt{})
	uassert.False(t, validName("a"+sep+"b"))
}
