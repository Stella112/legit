package registry

import (
	"strings"
	"testing"

	"gno.land/p/nt/avl/v0"

	"gno.land/p/nt/testutils/v0"
	"gno.land/p/nt/uassert/v0"
)

var (
	adm    = testutils.TestAddress("admin")
	maker  = testutils.TestAddress("maker")
	office = testutils.TestAddress("office")
	reg    = testutils.TestAddress("regulator")
	prov   = testutils.TestAddress("provider")
	shop   = testutils.TestAddress("shop")
	coll   = testutils.TestAddress("collector")
	rando  = testutils.TestAddress("rando")
)


func reset() {
	admin = adm
	issuers = avl.Tree{}
	outlets = avl.Tree{}
	integrators = avl.Tree{}
	tokens = avl.Tree{}
}

func TestRolesAndRevocation(cur realm, t *testing.T) {
	reset()
	testing.SetRealm(testing.NewUserRealm(adm))
	AddIssuer(cross(cur), maker, "Sample Pharma Ltd", KindMaker, "")
	AddIssuer(cross(cur), office, "Oshodi Market Office", KindOffice, "oshodi")
	AddIssuer(cross(cur), reg, "Sample Regulator", KindRegulator, "")
	AddIssuer(cross(cur), prov, "Sproxil-demo", KindProvider, "")
	uassert.True(t, IsIssuer(maker, KindMaker))
	uassert.False(t, IsIssuer(maker, KindOffice))
	uassert.True(t, IsIssuer(prov, KindProvider))

	// non-admin cannot add issuers
	testing.SetRealm(testing.NewUserRealm(rando))
	uassert.AbortsWithMessage(t, cur, "legit: NOT_ALLOWED", func() {
		AddIssuer(cross(cur), rando, "X", KindMaker, "")
	})
	// duplicate / bad input
	testing.SetRealm(testing.NewUserRealm(adm))
	uassert.AbortsWithMessage(t, cur, "legit: EXISTS", func() { AddIssuer(cross(cur), maker, "Dup", KindMaker, "") })
	uassert.AbortsWithMessage(t, cur, "legit: BAD_KIND", func() { AddIssuer(cross(cur), rando, "X", "king", "") })
	uassert.AbortsWithMessage(t, cur, "legit: BAD_NAME", func() { AddIssuer(cross(cur), rando, "", KindMaker, "") })
	uassert.AbortsWithMessage(t, cur, "legit: BAD_NAME", func() { AddIssuer(cross(cur), rando, strings.Repeat("a", 65), KindMaker, "") })
	uassert.AbortsWithMessage(t, cur, "legit: BAD_ZONE", func() { AddIssuer(cross(cur), rando, "Off", KindOffice, "Bad Zone") })

	// maker adds outlet; collector only by office
	testing.SetRealm(testing.NewUserRealm(maker))
	AddOutlet(cross(cur), shop, "Ade Pharmacy", "oshodi", OutletKindOutlet)
	uassert.True(t, IsOutlet(shop))
	uassert.AbortsWithMessage(t, cur, "legit: NOT_ALLOWED", func() {
		AddOutlet(cross(cur), coll, "Collector 1", "oshodi", OutletKindCollector)
	})
	testing.SetRealm(testing.NewUserRealm(prov))
	uassert.AbortsWithMessage(t, cur, "legit: NOT_ALLOWED", func() {
		AddOutlet(cross(cur), rando, "P", "oshodi", OutletKindOutlet)
	})
	testing.SetRealm(testing.NewUserRealm(office))
	AddOutlet(cross(cur), coll, "Collector 1", "other-ignored", OutletKindCollector)
	uassert.True(t, IsCollector(coll, "oshodi")) // zone inherited from office
	uassert.False(t, IsCollector(coll, "other-ignored"))
	uassert.Equal(t, "oshodi", ZoneOf(coll))
	uassert.Equal(t, string(office), string(IssuerOf(coll)))
	uassert.Equal(t, "Collector 1", NameOf(coll))

	// stranger cannot deactivate; own issuer can
	testing.SetRealm(testing.NewUserRealm(rando))
	uassert.AbortsWithMessage(t, cur, "legit: NOT_ALLOWED", func() { SetOutletActive(cross(cur), shop, false) })
	testing.SetRealm(testing.NewUserRealm(maker))
	SetOutletActive(cross(cur), shop, false)
	uassert.False(t, IsOutlet(shop))
	SetOutletActive(cross(cur), shop, true)
	uassert.True(t, IsOutlet(shop))

	// revoking the issuer disables its outlets too
	testing.SetRealm(testing.NewUserRealm(adm))
	SetIssuerActive(cross(cur), maker, false)
	uassert.False(t, IsIssuer(maker, KindMaker))
	uassert.False(t, IsOutlet(shop))
	uassert.False(t, IsActiveActor(shop))
	// revoked issuer cannot write
	testing.SetRealm(testing.NewUserRealm(maker))
	uassert.AbortsWithMessage(t, cur, "legit: NOT_ALLOWED", func() {
		AddOutlet(cross(cur), rando, "Z", "oshodi", OutletKindOutlet)
	})
	// restore
	testing.SetRealm(testing.NewUserRealm(adm))
	SetIssuerActive(cross(cur), maker, true)
	uassert.True(t, IsOutlet(shop))
}

func TestAdminTransfer(cur realm, t *testing.T) {
	reset()
	testing.SetRealm(testing.NewUserRealm(adm))
	TransferAdmin(cross(cur), rando)
	uassert.Equal(t, string(rando), string(Admin()))
	// old admin lost power
	uassert.AbortsWithMessage(t, cur, "legit: NOT_ALLOWED", func() { TransferAdmin(cross(cur), adm) })
	testing.SetRealm(testing.NewUserRealm(rando))
	uassert.AbortsWithMessage(t, cur, "legit: BAD_ADDRESS", func() { TransferAdmin(cross(cur), address("nope")) })
	TransferAdmin(cross(cur), adm)
}

func TestIntegratorAllowlist(cur realm, t *testing.T) {
	reset()
	testing.SetRealm(testing.NewUserRealm(adm))
	p := "gno.land/r/g1abc/legit/swap/v1"
	uassert.False(t, IntegratorAllowed(p, "PayFor"))
	AllowIntegrator(cross(cur), p, "PayFor,Other")
	uassert.True(t, IntegratorAllowed(p, "PayFor"))
	uassert.True(t, IntegratorAllowed(p, "Other"))
	uassert.False(t, IntegratorAllowed(p, "Pay"))      // only granted functions
	uassert.False(t, IntegratorAllowed(p, "PayFo"))    // no prefix match
	uassert.False(t, IntegratorAllowed(p, ""))
	uassert.False(t, IntegratorAllowed("gno.land/r/evil/x", "PayFor"))
	// bad input
	uassert.AbortsWithMessage(t, cur, "legit: BAD_INPUT", func() { AllowIntegrator(cross(cur), "gno.land/p/x", "PayFor") })
	uassert.AbortsWithMessage(t, cur, "legit: BAD_INPUT", func() { AllowIntegrator(cross(cur), p, "Pay For") })
	uassert.AbortsWithMessage(t, cur, "legit: BAD_INPUT", func() { AllowIntegrator(cross(cur), p, "A,,B") })
	// only admin
	testing.SetRealm(testing.NewUserRealm(rando))
	uassert.AbortsWithMessage(t, cur, "legit: NOT_ALLOWED", func() { AllowIntegrator(cross(cur), p, "PayFor") })
	uassert.AbortsWithMessage(t, cur, "legit: NOT_ALLOWED", func() { RevokeIntegrator(cross(cur), p) })
	testing.SetRealm(testing.NewUserRealm(adm))
	RevokeIntegrator(cross(cur), p)
	uassert.False(t, IntegratorAllowed(p, "PayFor"))
	uassert.AbortsWithMessage(t, cur, "legit: UNKNOWN", func() { RevokeIntegrator(cross(cur), p) })
}

func TestRealmCallerNotAdmin(cur realm, t *testing.T) {
	reset()
	// a code realm that is not the admin address cannot use admin functions
	testing.SetRealm(testing.NewCodeRealm("gno.land/r/evil/wrapper"))
	uassert.AbortsWithMessage(t, cur, "legit: NOT_ALLOWED", func() { AllowIntegrator(cross(cur), "gno.land/r/evil/wrapper", "PayFor") })
	uassert.AbortsWithMessage(t, cur, "legit: NOT_ALLOWED", func() { AddIssuer(cross(cur), maker, "M", KindMaker, "") })
}

func TestTokens(cur realm, t *testing.T) {
	reset()
	testing.SetRealm(testing.NewUserRealm(adm))
	tp := "gno.land/r/demo/foo20"
	uassert.False(t, TokenAllowed(tp))
	AllowToken(cross(cur), tp, "FOO")
	uassert.True(t, TokenAllowed(tp))
	RevokeToken(cross(cur), tp)
	uassert.False(t, TokenAllowed(tp))
	testing.SetRealm(testing.NewUserRealm(rando))
	uassert.AbortsWithMessage(t, cur, "legit: NOT_ALLOWED", func() { AllowToken(cross(cur), tp, "FOO") })
}

func TestRender(cur realm, t *testing.T) {
	reset()
	testing.SetRealm(testing.NewUserRealm(adm))
	AddIssuer(cross(cur), office, "Oshodi Market Office", KindOffice, "oshodi")
	AddIssuer(cross(cur), maker, "Evil [x](http://e)", KindMaker, "")
	testing.SetRealm(testing.NewUserRealm(office))
	AddOutlet(cross(cur), coll, "Collector 1", "x", OutletKindCollector)
	for _, p := range []string{"", "issuers", "integrators", "zone/oshodi"} {
		out := Render(p)
		uassert.True(t, len(out) > 10, "route "+p)
	}
	uassert.True(t, strings.Contains(Render("zone/oshodi"), "Collector 1"))
	uassert.False(t, strings.Contains(Render("issuers"), "[x](http://e)"), "user text must be sanitised")
	uassert.Equal(t, "404", Render("zone/Bad Zone"))
	uassert.Equal(t, "404", Render("nope"))
}
