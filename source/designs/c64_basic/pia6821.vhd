-- SPDX-License-Identifier: GPL-3.0-or-later
-- From Frank Eggen's 1541FPGA (rtl/pia6821.vhd, b5822a5), his own code; here the PIA of the Multi-Speeder V3 in drive A
-- (ms1541.vhd). Unchanged below this header.
-- 1541FPGA - PIA 6821/6521 in der Beschaltung des Multi-Speeder V3:
--   Port A  = Parallelport (PA0-PA7), CA1 Eingang, CA2 Ausgang (Handshake)
--   Port B  = PB0-PB5 waehlen die RAM-Bank (auf der Platine mit Pull-ups),
--             PB6/PB7, CB1/CB2 und beide IRQ-Ausgaenge sind unbeschaltet.
--
-- "ce" ist der Zyklusende-Impuls (fallende Flanke von E/PHI2): dann werden
-- Schreibzugriffe uebernommen und die Nebenwirkungen von Lesezugriffen
-- ausgefuehrt.
--
-- Einschraenkungen gegenueber dem Baustein:
--   * CA2 als Eingang (CRA5 = 0) setzt kein Flag (Leitung ist nur Ausgang)
--   * CB1/CB2 haben keine Funktion (unbeschaltet), CRB wird nur gespeichert

library ieee;
use ieee.std_logic_1164.all;

entity pia6821 is
  port (
    clk     : in  std_logic;
    reset   : in  std_logic;
    ce      : in  std_logic;
    cs      : in  std_logic;
    rw      : in  std_logic;                        -- 1 = lesen
    rs      : in  std_logic_vector(1 downto 0);
    din     : in  std_logic_vector(7 downto 0);
    dout    : out std_logic_vector(7 downto 0);
    pa_in   : in  std_logic_vector(7 downto 0);     -- Pegel an den Pins
    pa_out  : out std_logic_vector(7 downto 0);     -- ORA
    pa_ddr  : out std_logic_vector(7 downto 0);
    pb_out  : out std_logic_vector(7 downto 0);     -- ORB
    pb_ddr  : out std_logic_vector(7 downto 0);
    ca1     : in  std_logic;                        -- synchronisiert
    ca2_out : out std_logic;
    ca2_oe  : out std_logic
  );
end entity;

architecture rtl of pia6821 is
  signal ora, ddra, orb, ddrb : std_logic_vector(7 downto 0) := (others => '0');
  signal cra, crb             : std_logic_vector(5 downto 0) := (others => '0');
  signal irqa1                : std_logic := '0';
  signal ca1_d                : std_logic := '0';
  signal ca2_r                : std_logic := '1';
  signal pulse                : std_logic := '0';
  signal pa_rd, pb_rd         : std_logic_vector(7 downto 0);
begin
  pa_out <= ora;
  pa_ddr <= ddra;
  pb_out <= orb;
  pb_ddr <= ddrb;

  -- Port A liest die Pins; als Ausgang geschaltete Bits liefern ORA
  pa_rd <= (ora and ddra) or (pa_in and not ddra);
  -- Port B: Eingaenge liegen ueber Pull-ups auf 1
  pb_rd <= (orb and ddrb) or (not ddrb);

  with rs select dout <=
    pa_rd                when "00",
    irqa1 & '0' & cra    when "01",
    pb_rd                when "10",
    "00" & crb           when others;

  ca2_oe  <= cra(5);
  ca2_out <= cra(3) when cra(5 downto 4) = "11" else ca2_r;

  process (clk)
    variable ca1_act : boolean;
  begin
    if rising_edge(clk) then
      ca1_d   <= ca1;
      ca1_act := (cra(1) = '1' and ca1_d = '0' and ca1 = '1') or
                 (cra(1) = '0' and ca1_d = '1' and ca1 = '0');

      if ce = '1' then
        -- Impulsmodus: CA2 nach einem Zyklus wieder auf 1
        if pulse = '1' then
          ca2_r <= '1';
          pulse <= '0';
        end if;

        if cs = '1' and rw = '0' then
          case rs is
            when "00" =>
              if cra(2) = '1' then ora <= din; else ddra <= din; end if;
            when "01" =>
              cra <= din(5 downto 0);
              if din(5 downto 4) /= "10" then
                ca2_r <= '1';
              end if;
            when "10" =>
              if crb(2) = '1' then orb <= din; else ddrb <= din; end if;
            when others =>
              crb <= din(5 downto 0);
          end case;
        end if;

        if cs = '1' and rw = '1' and rs = "00" and cra(2) = '1' then
          irqa1 <= '0';                              -- Lesen von Port A
          if cra(5 downto 4) = "10" then
            ca2_r <= '0';                            -- Handshake/Impuls
            pulse <= cra(3);
          end if;
        end if;
      end if;

      if ca1_act then
        irqa1 <= '1';
        if cra(5 downto 3) = "100" then              -- Handshake-Modus
          ca2_r <= '1';
        end if;
      end if;

      if reset = '1' then
        ora <= (others => '0'); ddra <= (others => '0');
        orb <= (others => '0'); ddrb <= (others => '0');
        cra <= (others => '0'); crb  <= (others => '0');
        irqa1 <= '0'; ca2_r <= '1'; pulse <= '0';
      end if;
    end if;
  end process;
end architecture;
