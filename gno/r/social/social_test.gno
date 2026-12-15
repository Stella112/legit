package social

import (
	"chain"
	"chain/banker"
	"strings"
	"testing"

	"gno.land/p/g1ktlhgfn5rs6g3knqettqdyufjv3d8f376ful4m/legit/codeproof/v1"
	"gno.land/p/nt/testutils/v0"
	"gno.land/p/nt/uassert/v0"
	"gno.land/r/g1ktlhgfn5rs6g3knqettqdyufjv3d8f376ful4m/legit/core/v1"
	"gno.land/r/g1ktlhgfn5rs6g3knqettqdyufjv3d8f376ful4m/legit/registry/v1"
)

const corePath = "gno.land/r/g1ktlhgfn5rs6g3knqettqdyufjv3d8f376ful4m/legit/core/v1"

var (
	adminAddr = address("g1ktlhgfn5rs6g3knqettqdyufjv3d8f376ful4m")
	maker     = testutils.TestAddress("maker")
	prov      = testutils.TestAddress("provider")
	regu      = testutils.TestAddress("regulator")
	office    = testutils.TestAddress("office")
	ade       = testutils.TestAddress("ade")
	bola      = testutils.TestAddress("bola")
	coll      = testutils.TestAddress("collector")
	trader    = testutils.TestAddress("trader")
	fresh     = testutils.TestAddress("fresh")
	bank      = testutils.TestAddress("bank")
)

func h(s string) string { return codeproof.HashCode(s) }

func vecOf(i int) vec {
	for _, v := range vectors {
		if v.batch == "VEC-7" && v.index == i {
			return v
		}
	}
	panic("no vector")
}

func deposit(cur realm, from address, amt int64) {
	c := chain.Coins{{"ugnot", amt}}
	testing.IssueCoins(from, c)
	testing.SetOriginSend(c)
	banker.NewBanker(banker.BankerTypeRealmSend, cur).SendCoins(from, chain.PackageAddress(corePath), c)
}

func TestA0Setup(cur realm, t *testing.T) {
	testing.SetRealm(testing.NewUserRealm(adminAddr))
	registry.AddIssuer(cross(cur), maker, "Sample Pharma Ltd", registry.KindMaker, "")
	registry.AddIssuer(cross(cur), prov, "Sproxil-demo", registry.KindProvider, "")
	registry.AddIssuer(cross(cur), regu, "Sample Regulator", registry.KindRegulator, "")
	registry.AddIssuer(cross(cur), office, "Oshodi Market Office", registry.KindOffice, "oshodi")
	testing.SetRealm(testing.NewUserRealm(maker))
	registry.AddOutlet(cross(cur), ade, "Ade Pharmacy", "oshodi", registry.OutletKindOutlet)
	registry.AddOutlet(cross(cur), bola, "Bola Chemists", "oshodi", registry.OutletKindOutlet)
	core.RegisterBatch(cross(cur), "VEC-7", "medicine", "Amoxicillin 500mg", prov, 20991231, vecOf(0).root, 7)
	testing.SetRealm(testing.NewUserRealm(office))
	registry.AddOutlet(cross(cur), coll, "Collector 1", "oshodi", registry.OutletKindCollector)
	core.ApproveLevy(cross(cur), "oshodi", "stall", "Daily stall", 100, "N500", "D")
	testing.SetRealm(testing.NewUserRealm(coll))
	core.BindPayee(cross(cur), bank, h("b"))
	core.RecordCash(cross(cur), "oshodi", "stall", h("s1"), "D:20261215", h("CASH1"))
	core.RecordCash(cross(cur), "oshodi", "stall", h("s2"), "D:20261215", h("CASH2"))
	testing.SetRealm(testing.NewUserRealm(ade))
	core.Sell(cross(cur), "VEC-7", 0, vecOf(0).h, vecOf(0).proof)
	core.Sell(cross(cur), "VEC-7", 1, vecOf(1).h, vecOf(1).proof)
}

func TestReviewPack(cur realm, t *testing.T) {
	code := vecOf(0).code
	testing.SetRealm(testing.NewUserRealm(fresh))
	uassert.AbortsWithMessage(t, cur, "legit: BAD_RATING", func() { ReviewPack(cross(cur), "VEC-7", 0, code, 6, "ok") })
	uassert.AbortsWithMessage(t, cur, "legit: BAD_TEXT", func() { ReviewPack(cross(cur), "VEC-7", 0, code, 5, strings.Repeat("a", 281)) })
	uassert.AbortsWithMessage(t, cur, "legit: BAD_CODE", func() { ReviewPack(cross(cur), "VEC-7", 0, "WRONGCODE2", 5, "ok") })
	uassert.AbortsWithMessage(t, cur, "legit: NOT_SOLD", func() { ReviewPack(cross(cur), "VEC-7", 3, vecOf(3).code, 5, "ok") })
	uassert.AbortsWithMessage(t, cur, "legit: NOT_SOLD", func() { ReviewPack(cross(cur), "NOPE", 0, code, 5, "ok") })
	ReviewPack(cross(cur), "VEC-7", 0, code, 4, "Helpful [x](http://evil) staff")
	uassert.AbortsWithMessage(t, cur, "legit: ALREADY_USED", func() { ReviewPack(cross(cur), "VEC-7", 0, code, 5, "again") })
	// the seller, or another outlet of the same maker, cannot review the seller
	testing.SetRealm(testing.NewUserRealm(bola))
	uassert.AbortsWithMessage(t, cur, "legit: SELF_DEALING", func() { ReviewPack(cross(cur), "VEC-7", 1, vecOf(1).code, 5, "great") })

	uassert.True(t, strings.HasSuffix(Summary(ade), "|reviews=1|average=4.0"), Summary(ade))
	// privacy: the page shows outlet and rating only
	out := Render("seller/" + string(ade))
	uassert.True(t, strings.Contains(out, "**4/5**"))
	for _, secret := range []string{"VEC-7", "Amoxicillin", "medicine", code, vecOf(0).h, string(fresh), "[x](http://evil)"} {
		uassert.False(t, strings.Contains(out, secret), "leaked "+secret)
	}
}

func TestBoardAndReceiptReview(cur realm, t *testing.T) {
	testing.SetRealm(testing.NewUserRealm(trader))
	uassert.AbortsWithMessage(t, cur, "legit: NO_RECEIPT", func() { Post(cross(cur), "oshodi", "hello") })
	deposit(cur, trader, 100)
	core.PayLevy(cross(cur), "oshodi", "stall", h("s3"), "D:20261215", coll)
	rid := core.Paid("oshodi", "stall", h("s3"), "D:20261215")

	uassert.AbortsWithMessage(t, cur, "legit: NO_RECEIPT", func() { Post(cross(cur), "other", "hello") })
	Post(cross(cur), "oshodi", "Gate 2 is open")
	uassert.AbortsWithMessage(t, cur, "legit: RATE_LIMIT", func() { Post(cross(cur), "oshodi", "spam") })
	testing.SkipHeights(720) // one hour of 5s test blocks
	testing.SetRealm(testing.NewUserRealm(trader))
	Post(cross(cur), "oshodi", "Second post")
	uassert.True(t, strings.Contains(Render("zone/oshodi"), "Second post"))
	uassert.True(t, strings.Contains(Render("zone/oshodi"), "legit/registry/v1:zone/oshodi)"), "board links to the authorised collectors")

	// receipt reviews: payer only, once
	testing.SetRealm(testing.NewUserRealm(fresh))
	uassert.AbortsWithMessage(t, cur, "legit: NOT_ALLOWED", func() { ReviewReceipt(cross(cur), rid, 5, "x") })
	uassert.AbortsWithMessage(t, cur, "legit: UNKNOWN_RECEIPT", func() { ReviewReceipt(cross(cur), "R999", 5, "x") })
	testing.SetRealm(testing.NewUserRealm(trader))
	ReviewReceipt(cross(cur), rid, 5, "Polite")
	uassert.AbortsWithMessage(t, cur, "legit: ALREADY_USED", func() { ReviewReceipt(cross(cur), rid, 5, "x") })
	// a correction does not unlock a second review
	testing.SetRealm(testing.NewUserRealm(coll))
	core.Correct(cross(cur), rid, h("fixed"))
	cid := core.Paid("oshodi", "stall", h("s3"), "D:20261215")
	testing.SetRealm(testing.NewUserRealm(trader))
	uassert.AbortsWithMessage(t, cur, "legit: ALREADY_USED", func() { ReviewReceipt(cross(cur), cid, 5, "x") })

	// access lapses after 30 days
	testing.SkipHeights(30*86400/5 + 1)
	testing.SetRealm(testing.NewUserRealm(trader))
	uassert.AbortsWithMessage(t, cur, "legit: NO_RECEIPT", func() { Post(cross(cur), "oshodi", "late") })
}

func TestAttestedReviewAndReport(cur realm, t *testing.T) {
	r1 := core.Paid("oshodi", "stall", h("s1"), "D:20261215")
	r2 := core.Paid("oshodi", "stall", h("s2"), "D:20261215")
	testing.SetRealm(testing.NewUserRealm(fresh)) // a fresh address with no history
	uassert.AbortsWithMessage(t, cur, "legit: BAD_CODE", func() { ReportCollector(cross(cur), "oshodi", coll, r1, "NOPE", "x") })
	uassert.AbortsWithMessage(t, cur, "legit: BAD_COLLECTOR", func() { ReportCollector(cross(cur), "oshodi", fresh, r1, "CASH1", "x") })
	ReportCollector(cross(cur), "oshodi", coll, r1, "CASH1", "Asked for extra")
	uassert.AbortsWithMessage(t, cur, "legit: ALREADY_USED", func() { ReportCollector(cross(cur), "oshodi", coll, r1, "CASH1", "x") })
	// the revealed code is now public, so it must not unlock a review either
	uassert.AbortsWithMessage(t, cur, "legit: ALREADY_USED", func() { ReviewAttested(cross(cur), r1, "CASH1", 1, "x") })
	uassert.AbortsWithMessage(t, cur, "legit: BAD_CODE", func() { ReviewAttested(cross(cur), r2, "CASH1", 1, "x") })
	ReviewAttested(cross(cur), r2, "CASH2", 1, "Rude")
	out := Render("zone/oshodi")
	uassert.True(t, strings.Contains(out, "Asked for extra"))
	uassert.False(t, strings.Contains(out, string(fresh)), "reporter address must not be shown")
}

func TestAlerts(cur realm, t *testing.T) {
	testing.SetRealm(testing.NewUserRealm(ade))
	uassert.AbortsWithMessage(t, cur, "legit: NOT_ALLOWED", func() { Alert(cross(cur), "VEC-7", "x") })
	testing.SetRealm(testing.NewUserRealm(regu))
	uassert.AbortsWithMessage(t, cur, "legit: UNKNOWN_BATCH", func() { Alert(cross(cur), "NOPE", "x") })
	Alert(cross(cur), "VEC-7", "Check the seal")
	core.Recall(cross(cur), "VEC-7", "CONTAMINATION") // alerts automatically
	out := Render("alerts")
	uassert.True(t, strings.Contains(out, "Check the seal"))
	uassert.True(t, strings.Contains(out, "**RECALL**"))
	for _, p := range []string{"nope", "zone/Bad Zone", "seller/g1nobody"} {
		uassert.Equal(t, "404", Render(p))
	}
	uassert.True(t, len(Render("")) > 10)
}
