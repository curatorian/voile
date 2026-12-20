defmodule VoileWeb.UserAuthPausTest do
  # Exercises the real PAuS user upsert/mapping logic (identifier-first
  # lookup, email migration, new-user creation) without network.
  use Voile.DataCase, async: false

  alias Voile.Repo
  alias Voile.Schema.Accounts
  import Voile.AccountsFixtures

  defp paus_profile(email, identifier, opts \\ []) do
    %{
      "email" => email,
      "username" => opts[:username] || email |> String.split("@") |> hd(),
      "name" => opts[:name] || "PAuS User",
      "image_url" => nil,
      "accounts" => [
        %{
          "is_active" => true,
          "name" => opts[:name] || "PAuS User",
          "number" => identifier,
          "group_name" => opts[:group_name] || "Mahasiswa",
          "faculty_name" =>
            opts[:faculty_name] || "Fakultas Matematika dan Ilmu Pengetahuan Alam",
          "unit_name" => opts[:unit_name] || "Fakultas Matematika dan Ilmu Pengetahuan Alam",
          "birthdate" => opts[:birthdate] || "2000-01-01",
          "gender" => opts[:gender] || "L"
        }
      ]
    }
  end

  describe "make_user_from_paus/1 (callback user resolution)" do
    test "creates a new user from a fresh PAuS profile" do
      email = unique_user_email()
      profile = paus_profile(email, "2110999")

      assert {:error, :no_user} = lookup_by_email(email)

      user = VoileWeb.UserAuthPaus.make_user_from_paus(profile)

      assert user.email == email
      assert user.identifier == Decimal.new("2110999")
      # PAuS users are pre-confirmed — the SSO act confirms identity
      refute is_nil(user.confirmed_at)
    end

    test "matches an existing user by institution identifier, migrating email" do
      # Imported gmail account that already has the institution identifier
      existing = user_fixture(%{email: "imported@gmail.com", identifier: Decimal.new("2110888")})
      paus_email = "2110888@unpad.ac.id"

      profile = paus_profile(paus_email, "2110888")
      user = VoileWeb.UserAuthPaus.make_user_from_paus(profile)

      # Same user record — matched by identifier, not email
      assert user.id == existing.id
      # Stored email migrated to the institution email
      assert user.email == paus_email
    end

    test "falls back to email lookup when no identifier matches" do
      existing = user_fixture(%{email: "sso-user@unpad.ac.id"})

      profile = paus_profile("sso-user@unpad.ac.id", "2117777")
      user = VoileWeb.UserAuthPaus.make_user_from_paus(profile)

      assert user.id == existing.id
    end

    test "updates last_login on repeated PAuS logins" do
      email = unique_user_email()
      profile = paus_profile(email, "2116666")

      first = VoileWeb.UserAuthPaus.make_user_from_paus(profile)
      second = VoileWeb.UserAuthPaus.make_user_from_paus(profile)

      assert first.id == second.id

      reloaded = Repo.get!(Accounts.User, second.id)
      refute is_nil(reloaded.last_login)
    end

    test "does not create a duplicate when two callbacks race on email" do
      email = unique_user_email()
      profile = paus_profile(email, "2115555")

      user1 = VoileWeb.UserAuthPaus.make_user_from_paus(profile)
      # Second callback with the same profile (e.g. double-submit)
      user2 = VoileWeb.UserAuthPaus.make_user_from_paus(profile)

      assert user1.id == user2.id
      assert [%Accounts.User{}] = Repo.all(from(u in Accounts.User, where: u.email == ^email))
    end
  end

  defp lookup_by_email(email) do
    case Accounts.get_user_by_email(email) do
      nil -> {:error, :no_user}
      _user -> {:ok, :user}
    end
  end

  defp username(nil), do: nil
end
