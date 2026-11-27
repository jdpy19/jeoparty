defmodule Jeoparty.Accounts.User do
  use Ecto.Schema
  import Ecto.Changeset

  schema "users" do
    field :email, :string
    field :username, :string, default: "Player"
    field :avatar, :string, default: "owl"
    field :button_color, :string, default: "red"
    field :password, :string, virtual: true, redact: true
    field :hashed_password, :string, redact: true
    field :confirmed_at, :utc_datetime
    field :onboarded_at, :utc_datetime
    field :signature, :string, redact: true
    field :authenticated_at, :utc_datetime, virtual: true

    timestamps(type: :utc_datetime)
  end

  @doc """
  A user changeset for registering or changing the email.

  It requires the email to change otherwise an error is added.

  ## Options

    * `:validate_unique` - Set to false if you don't want to validate the
      uniqueness of the email, useful when displaying live validations.
      Defaults to `true`.
  """
  def email_changeset(user, attrs, opts \\ []) do
    user
    |> cast(attrs, [:email])
    |> validate_email(opts)
  end

  def profile_changeset(user, attrs) do
    user
    |> cast(attrs, [:username, :button_color, :avatar])
    |> validate_required([:username, :button_color, :avatar])
    |> validate_length(:username, min: 2, max: 24)
    |> validate_format(:username, ~r/^[[:alnum:] _-]+$/)
    |> validate_inclusion(:button_color, ~w(red blue green purple orange))
    |> validate_inclusion(
      :avatar,
      ~w(owl fox penguin lion tiger bear panda koala raccoon cat dog rabbit frog octopus llama flamingo lion_formal fox_formal owl_formal bear_formal wolf_formal stag_formal tiger_formal eagle_formal fox_feminine lioness_feminine owl_feminine rabbit_feminine panther_feminine swan_feminine deer_feminine wolf_feminine strawberry_bear banana_monkey blueberry_bunny orange_fox apple_cat grape_mouse lemon_chick pear_penguin kiwi_koala watermelon_frog peach_pig pineapple_hedgehog cherry_hamster coconut_otter mango_dog raspberry_raccoon avocado_turtle plum_owl)
    )
  end

  def onboarding_changeset(user, attrs) do
    user
    |> profile_changeset(attrs)
    |> cast(attrs, [:signature])
    |> validate_required([:signature])
    |> validate_length(:signature, max: 150_000, count: :bytes)
    |> validate_change(:signature, &validate_signature/2)
  end

  def onboarding_complete?(%__MODULE__{} = user) do
    not is_nil(user.onboarded_at) and is_binary(user.signature) and user.signature != ""
  end

  defp validate_signature(:signature, "data:image/png;base64," <> encoded)
       when byte_size(encoded) <= 150_000 do
    case Base.decode64(encoded) do
      {:ok, <<137, 80, 78, 71, 13, 10, 26, 10, _::binary>>} -> []
      _ -> [signature: "must be a drawing"]
    end
  end

  defp validate_signature(:signature, _), do: [signature: "must be a drawing"]

  defp validate_email(changeset, opts) do
    changeset =
      changeset
      |> validate_required([:email])
      |> validate_format(:email, ~r/^[^@,;\s]+@[^@,;\s]+$/,
        message: "must have the @ sign and no spaces"
      )
      |> validate_length(:email, max: 160)

    if Keyword.get(opts, :validate_unique, true) do
      changeset
      |> unsafe_validate_unique(:email, Jeoparty.Repo)
      |> unique_constraint(:email)
      |> validate_email_changed()
    else
      changeset
    end
  end

  defp validate_email_changed(changeset) do
    if get_field(changeset, :email) && get_change(changeset, :email) == nil do
      add_error(changeset, :email, "did not change")
    else
      changeset
    end
  end

  @doc """
  A user changeset for changing the password.

  It is important to validate the length of the password, as long passwords may
  be very expensive to hash for certain algorithms.

  ## Options

    * `:hash_password` - Hashes the password so it can be stored securely
      in the database and ensures the password field is cleared to prevent
      leaks in the logs. If password hashing is not needed and clearing the
      password field is not desired (like when using this changeset for
      validations on a LiveView form), this option can be set to `false`.
      Defaults to `true`.
  """
  def password_changeset(user, attrs, opts \\ []) do
    user
    |> cast(attrs, [:password])
    |> validate_confirmation(:password, message: "does not match password")
    |> validate_password(opts)
  end

  defp validate_password(changeset, opts) do
    changeset
    |> validate_required([:password])
    |> validate_length(:password, min: 12, max: 72)
    # Examples of additional password validation:
    # |> validate_format(:password, ~r/[a-z]/, message: "at least one lower case character")
    # |> validate_format(:password, ~r/[A-Z]/, message: "at least one upper case character")
    # |> validate_format(:password, ~r/[!?@#$%^&*_0-9]/, message: "at least one digit or punctuation character")
    |> maybe_hash_password(opts)
  end

  defp maybe_hash_password(changeset, opts) do
    hash_password? = Keyword.get(opts, :hash_password, true)
    password = get_change(changeset, :password)

    if hash_password? && password && changeset.valid? do
      changeset
      # If using Bcrypt, then further validate it is at most 72 bytes long
      |> validate_length(:password, max: 72, count: :bytes)
      # Hashing could be done with `Ecto.Changeset.prepare_changes/2`, but that
      # would keep the database transaction open longer and hurt performance.
      |> put_change(:hashed_password, Bcrypt.hash_pwd_salt(password))
      |> delete_change(:password)
    else
      changeset
    end
  end

  @doc """
  Confirms the account by setting `confirmed_at`.
  """
  def confirm_changeset(user) do
    now = DateTime.utc_now(:second)
    change(user, confirmed_at: now)
  end

  @doc """
  Verifies the password.

  If there is no user or the user doesn't have a password, we call
  `Bcrypt.no_user_verify/0` to avoid timing attacks.
  """
  def valid_password?(%Jeoparty.Accounts.User{hashed_password: hashed_password}, password)
      when is_binary(hashed_password) and byte_size(password) > 0 do
    Bcrypt.verify_pass(password, hashed_password)
  end

  def valid_password?(_, _) do
    Bcrypt.no_user_verify()
    false
  end
end
